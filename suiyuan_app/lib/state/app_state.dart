import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../config/amap_config.dart';
import '../config/backend_config.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/backend_api.dart';
import '../services/checkin_service.dart';
import '../services/location_service.dart';
import '../services/parking_service.dart';
import '../services/poi_service.dart';
import '../services/recommendation_service.dart';
import '../services/review_service.dart';

/// 全局状态：一份业务逻辑同时驱动 iOS / Android 两端 UI。
class AppState extends ChangeNotifier {
  AppState({
    LocationService? locationService,
    PoiService? poiService,
    ParkingRepository? parkingRepo,
    CheckinApi? checkinApi,
    BackendApi? backend,
    AuthService? authService,
  })  : locationService = locationService ?? LocationService(),
        poiService = poiService ?? PoiService(),
        recommend = const RecommendationService(),
        reviewService = const ReviewService(),
        authService = authService ?? AuthService(),
        backend = backend ?? BackendApi() {
    _baseSpots = MockData.load();
    spots = _baseSpots;
    demoApi = DemoCheckinApi();
    checkinService = CheckinService(
      api: checkinApi ?? RoutingCheckinApi(this.backend, demoApi),
    );
    parkingRepository = parkingRepo ??
        RoutingParkingRepository(
            this.backend, MockParkingRepository(spots));
  }

  final LocationService locationService;
  final PoiService poiService;
  final RecommendationService recommend;
  final ReviewService reviewService;

  /// 账号体系（手机号 / 自定义账号名）
  final AuthService authService;

  // —— 登录状态 ——
  AuthUser? authUser;
  bool authReady = false; // 启动时恢复会话完成
  bool authBusy = false; // 登录 / 注册请求进行中
  String? authError; // 可直接展示的失败原因
  bool guestMode = false; // 用户主动选择「先随便逛逛」
  bool _initStarted = false;
  bool _locationStarted = false;

  /// 有正式账号（手机号或账号名）
  bool get loggedIn => authUser != null && !authUser!.isGuest;

  /// 当前是游客身份（含未登录）
  bool get isGuest => authUser?.isGuest ?? true;

  /// 后端 API；在线时所有打卡 / 评价 / 拉踩 / 车位写入 MySQL + Redis。
  final BackendApi backend;
  bool online = false;
  bool _remoteLoaded = false;

  late final DemoCheckinApi demoApi;
  late final CheckinService checkinService;
  late final ParkingRepository parkingRepository;

  /// 注意不能是 final：连上后端或拉到真实 POI 时会整体替换这份列表。
  /// 早前写成 late final，`_loadRemoteSpots` 里的第二次赋值会抛
  /// LateInitializationError，只是因为后端一直离线才没暴露。
  late List<Spot> spots;

  /// 基础点位池（演示数据或后端返回）。真实 POI 每次按半径重新检索，
  /// 都以它为基准重建，避免反复抽签把同一个 POI 重复追加进去。
  List<Spot> _baseSpots = <Spot>[];

  StreamSubscription<LocationFix>? _locationSub;
  StreamSubscription<String>? _locationErrorSub;

  // —— 定位 ——
  LocationFix? fix;
  bool locating = false;
  String? locationError;
  bool livePoiRequested = false;
  bool _livePoiLoading = false;
  String? approvalNumber; // 高德审图号（合规必须展示）

  // —— 筛选与排序 ——
  FilterOptions filter = FilterOptions();
  SortMode sort = SortMode.rating;
  ReviewFilter reviewFilter = ReviewFilter.all;

  // —— 抽卡 ——
  Spot? current;
  String? lastDrawId;
  int draws = 0;
  bool revealedDraw = true;

  /// 抽不到时给出的具体原因（半径太小 / 条件太窄），用于引导用户放宽。
  String? drawEmptyHint;

  /// 当前筛选后仍可参与抽签的点位数。
  int get candidateCount => filtered.length;

  // —— 偏好 ——
  bool highRatedFirst = true;
  bool freeFirst = false;
  bool blind = false;

  // —— 用户数据 ——
  final Set<String> favorites = <String>{};
  final Map<String, CheckinProof> checkins = <String, CheckinProof>{};
  final Set<String> likedReviews = <String>{};
  final Set<String> dislikedReviews = <String>{};
  final Set<String> revealedReviews = <String>{};
  int myReviews = 0;

  bool get isDemoCheckin => identical(checkinService.api, demoApi);
  bool get canSimulateArrival => isDemoCheckin && demoApi.canSimulate;

  List<Spot> get filtered => recommend.applyFilter(spots, filter);
  List<Spot> get sorted => recommend.applySort(filtered, sort);

  bool isChecked(String id) => checkins.containsKey(id);
  bool isFavorite(String id) => favorites.contains(id);
  Spot? byId(String id) {
    for (final s in spots) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<void> init() async {
    if (_initStarted) return;
    _initStarted = true;

    // 先恢复登录会话：有正式账号就走账号 token，否则等用户选择游客模式
    await _restoreSession();
    if (online) {
      await _loadRemoteSpots(MockData.defaultLat, MockData.defaultLng);
    }
  }

  /// 进入主界面后才申请定位权限（登录页不该先弹定位授权）
  Future<void> startLocation() async {
    if (_locationStarted) return;
    _locationStarted = true;

    await locationService.init();
    _locationSub = locationService.stream.listen(_onFix);
    // 定位失败/超时/权限异常都要让 UI 立刻看到具体原因，而不是一直转圈
    _locationErrorSub = locationService.errors.listen((String message) {
      locationError = message;
      locating = false;
      notifyListeners();
    });

    final granted = await locationService.ensurePermission();
    if (granted) {
      locating = true;
      notifyListeners();
      await locationService.start();
    } else {
      locating = false;
      locationError = locationService.lastError ??
          '未授权定位，正在使用默认位置（杭州黄龙）演示';
      notifyListeners();
    }
  }

  void _onFix(LocationFix value) {
    fix = value;
    locationError = null;
    locating = false;
    // 演示点位集中在杭州；用户不在附近时保留示例距离，避免列表被半径过滤清空
    final demoDistance = haversineMeters(
      value.latitude,
      value.longitude,
      MockData.defaultLat,
      MockData.defaultLng,
    );
    if (demoDistance < 100000) {
      for (final s in spots) {
        s.distanceMeters = haversineMeters(
          value.latitude,
          value.longitude,
          s.latitude,
          s.longitude,
        );
      }
    } else {
      locationError = '当前不在演示数据范围内，距离按杭州示例计算';
    }
    notifyListeners();
    _loadRemoteSpots(value.latitude, value.longitude);
    _loadLivePoi();
  }

  /// 在线时用后端 MySQL 中的点位与评价替换演示数据（只替换一次）。
  /// 服务端已折叠的评价会带正文返回，由客户端 UI 折叠展示，支持「仍要查看」。
  Future<void> _loadRemoteSpots(double lat, double lng) async {
    if (!online || _remoteLoaded) return;
    try {
      final list = await backend.fetchNearby(
        lat: lat,
        lng: lng,
        filter: filter,
        sort: sort,
      );
      if (list.isEmpty) return;
      _remoteLoaded = true;
      _baseSpots = list;
      spots = list;
      await Future.wait(spots.map((Spot s) async {
        try {
          s.reviews = await backend.fetchReviews(s.id, reveal: true);
        } catch (_) {
          // 单个点位评价失败不影响整体
        }
      }));
      notifyListeners();
    } catch (_) {
      online = false;
    }
  }

  /// 配好 Web 服务 Key 后自动补一批高德真实 POI；失败静默回退演示数据。
  ///
  /// [force] 为 true 时按当前半径重新检索（用户切换半径档位时调用）。
  Future<void> _loadLivePoi({bool force = false}) async {
    if (fix == null || !AmapConfig.isWebKeyConfigured) return;
    if (!force && livePoiRequested) return;
    if (_livePoiLoading) return;
    _livePoiLoading = true;
    livePoiRequested = true;
    final current = fix!;
    try {
      // 半径必须跟着筛选走：选了「1km 内」却仍按 15km 检索，
      // 前端只是把结果过滤掉，等于白搜一次，附近的小公园永远进不来。
      final live = await poiService.fetchNearby(current, radius: poiRadiusMeters);
      if (live.isEmpty) return;

      final awayFromDemo = haversineMeters(
            current.latitude,
            current.longitude,
            MockData.defaultLat,
            MockData.defaultLng,
          ) >
          100000;

      if (awayFromDemo) {
        // 用户不在演示数据覆盖范围内：直接换成当地的真实 POI，
        // 否则「杭州示例点位」会和「本地真实点位」混在一张列表里，距离毫无意义。
        spots = live;
      } else {
        // 在杭州：保留带实拍图/评价/车位的精选演示点位，真实 POI 追加在后。
        final known = _baseSpots.map((Spot s) => s.id).toSet();
        final merged = List<Spot>.of(_baseSpots);
        for (final s in live) {
          if (known.add(s.id)) merged.add(s);
        }
        spots = merged;
      }
      _syncCurrent();
      notifyListeners();
    } catch (_) {
      // 演示数据已经可用，网络失败不打断体验
    } finally {
      _livePoiLoading = false;
    }
  }

  /// 高德周边检索的半径（米）。「不限」时取默认检索半径。
  int get poiRadiusMeters {
    final km = filter.maxDistanceKm;
    if (km == null) return AmapConfig.defaultSearchRadiusMeters;
    return (km * 1000).round().clamp(300, 30000);
  }

  Future<void> retryLocation() async {
    locationError = null;
    locating = true;
    notifyListeners();
    final granted = await locationService.ensurePermission();
    if (!granted) {
      locating = false;
      locationError =
          locationService.lastError ?? '定位权限未开启，可在系统设置中打开';
      notifyListeners();
      return;
    }
    // 上一次可能已经 start 过但没拿到坐标（Key 无效 / 室内信号弱），
    // start() 有幂等保护，必须先 stop 才能真正重新发起定位。
    locationService.stop();
    await locationService.start();
  }

  // —— 账号：注册 / 登录 / 退出 ——
  Future<void> _restoreSession() async {
    try {
      final restored = await authService.restore();
      if (restored != null) {
        authUser = restored;
        backend.attachToken(authService.token);
        online = true;
        guestMode = false;
      }
    } catch (_) {
      // 恢复失败按未登录处理，不阻塞启动
    } finally {
      authReady = true;
      notifyListeners();
    }
  }

  /// 手机号或自定义账号名注册
  Future<bool> register({
    required String account,
    required String accountType,
    required String password,
    String? nickname,
  }) async {
    authBusy = true;
    authError = null;
    notifyListeners();
    try {
      final user = await authService.register(
        account: account,
        accountType: accountType,
        password: password,
        nickname: nickname,
      );
      await _onAuthenticated(user);
      return true;
    } on AuthException catch (e) {
      authError = e.message;
      return false;
    } catch (_) {
      authError = _networkHint();
      return false;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  /// 登录失败最常见的原因是手机连不上电脑，
  /// 直接把实际请求地址显示出来，比一句「网络异常」有用得多。
  String _networkHint() =>
      '连不上服务器（${BackendConfig.effectiveBaseUrl}）。'
      '请确认后端已启动、手机与电脑在同一 Wi-Fi；也可以先用游客模式';

  /// 账号 = 手机号或账号名，服务端自动识别
  Future<bool> login({
    required String account,
    required String password,
  }) async {
    authBusy = true;
    authError = null;
    notifyListeners();
    try {
      final user = await authService.login(account: account, password: password);
      await _onAuthenticated(user);
      return true;
    } on AuthException catch (e) {
      authError = e.message;
      return false;
    } catch (_) {
      authError = _networkHint();
      return false;
    } finally {
      authBusy = false;
      notifyListeners();
    }
  }

  /// 游客逛逛：用设备号建一个游客账号，功能都能用，只是没有跨设备身份
  Future<void> continueAsGuest() async {
    guestMode = true;
    authError = null;
    notifyListeners();
    if (backend.hasToken) {
      online = true;
      return;
    }
    final raw = await backend.init();
    if (raw != null) {
      authUser = AuthUser.fromJson(<String, dynamic>{...raw, 'isGuest': true});
      online = true;
    } else {
      online = false;
    }
    notifyListeners();
  }

  /// 游客状态下点「去登录」：退出游客态，回到登录页
  void toLogin() {
    guestMode = false;
    authError = null;
    notifyListeners();
  }

  Future<void> logout() async {
    authBusy = true;
    notifyListeners();
    try {
      await authService.logout();
    } catch (_) {
      // 本地会话无论如何都要清掉
    }
    backend.attachToken(null);
    online = false;
    authUser = null;
    guestMode = false;
    _remoteLoaded = false;
    _clearAccountScopedState();
    authBusy = false;
    notifyListeners();
  }

  Future<void> _onAuthenticated(AuthUser user) async {
    authUser = user;
    guestMode = false;
    authError = null;
    backend.attachToken(authService.token);
    online = true;
    _remoteLoaded = false;
    // 换账号必须清掉上一个账号的本地痕迹，否则收藏/打卡会串号
    _clearAccountScopedState();
    notifyListeners();
    await _loadRemoteSpots(
      fix?.latitude ?? MockData.defaultLat,
      fix?.longitude ?? MockData.defaultLng,
    );
    _loadLivePoi(force: true);
  }

  void _clearAccountScopedState() {
    favorites.clear();
    checkins.clear();
    likedReviews.clear();
    dislikedReviews.clear();
    revealedReviews.clear();
    myReviews = 0;
    draws = 0;
    current = null;
    lastDrawId = null;
    drawEmptyHint = null;
  }

  /// 供表单校验等场景主动刷新界面
  void notify() => notifyListeners();

  /// 注册前检查账号名 / 手机号是否已被占用
  Future<bool> isAccountAvailable(String account, {String type = 'auto'}) =>
      authService.isAvailable(account, type: type);

  /// 修改昵称；失败时把原因放到 authError 上给 UI 提示
  Future<bool> updateNickname(String nickname) async {
    final value = nickname.trim();
    if (value.isEmpty) {
      authError = '昵称不能为空';
      notifyListeners();
      return false;
    }
    try {
      authUser = await authService.updateProfile(nickname: value);
      authError = null;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      authError = e.message;
      notifyListeners();
      return false;
    } catch (_) {
      authError = _networkHint();
      notifyListeners();
      return false;
    }
  }

  Future<String?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      await authService.changePassword(
          oldPassword: oldPassword, newPassword: newPassword);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return '网络异常，请稍后重试';
    }
  }

  // —— 抽卡与筛选 ——
  void draw() {
    current = recommend.draw(
      pool: spots,
      filter: filter,
      lastId: lastDrawId,
      highRatedFirst: highRatedFirst,
      freeFirst: freeFirst,
    );
    if (current != null) {
      lastDrawId = current!.id;
      draws++;
      revealedDraw = !blind;
      drawEmptyHint = null;
    } else {
      drawEmptyHint = _buildEmptyHint();
    }
    notifyListeners();
  }

  /// 抽不到时说清是哪一个条件把池子清空了，而不是只丢一句「缘分没来」。
  String _buildEmptyHint() {
    final typeLabel = filter.type?.label ?? '去处';
    final extras = <String>[
      if (filter.cost == CostMode.freeOnly) '只看免费',
      if (filter.parkingOnly) '有空位',
      if (filter.hideFull) '避开满位',
    ];
    final suffix = extras.isEmpty ? '' : '（${extras.join('·')}）';
    if (filter.maxDistanceKm != null) {
      return '${filter.radiusLabel}$typeLabel$suffix 暂时没有可选点位，'
          '把半径放宽到 ${_nextRadiusLabel()}，或选「不限」再抽一次';
    }
    return '当前条件$suffix 下没有可选点位，试着放宽类型或费用筛选再抽一次';
  }

  /// 提示里推荐的下一个更宽的半径档位。
  String _nextRadiusLabel() {
    final presets = FilterOptions.radiusPresets;
    final km = filter.maxDistanceKm;
    if (km == null) return '不限';
    for (final p in presets) {
      if (p != null && p > km) return '${p.round()}km 内';
    }
    return '不限';
  }

  void revealDraw() {
    revealedDraw = true;
    notifyListeners();
  }

  void setType(SpotType? type) {
    filter.type = type;
    _syncCurrent();
    notifyListeners();
  }

  void setCost(CostMode mode) {
    filter.cost = mode;
    _syncCurrent();
    notifyListeners();
  }

  void setParkingOnly(bool value) {
    filter.parkingOnly = value;
    _syncCurrent();
    notifyListeners();
  }

  /// 设置抽签半径。[km] 为 null 表示不限范围。
  void setRadius(double? km) {
    if (filter.matchesRadius(km)) return;
    filter.maxDistanceKm = km;
    drawEmptyHint = null;
    _syncCurrent();
    notifyListeners();
    // 半径变了要按新半径重新检索真实 POI，否则「1km 内」只是把
    // 上一次 15km 的结果过滤掉，附近的小点位永远进不了候选池。
    _loadLivePoi(force: true);
  }

  void setSort(SortMode mode) {
    sort = mode;
    notifyListeners();
  }

  void setReviewFilter(ReviewFilter mode) {
    reviewFilter = mode;
    notifyListeners();
  }

  void _syncCurrent() {
    drawEmptyHint = null;
    if (current != null && !filtered.any((s) => s.id == current!.id)) {
      current = null;
    }
  }

  void setPreference(String key, bool value) {
    switch (key) {
      case 'highRatedFirst':
        highRatedFirst = value;
        break;
      case 'freeFirst':
        freeFirst = value;
        break;
      case 'blind':
        blind = value;
        break;
      case 'hideFull':
        filter.hideFull = value;
        _syncCurrent();
        break;
    }
    notifyListeners();
  }

  void setSimulateArrival(bool value) {
    if (canSimulateArrival) demoApi.simulateArrival = value;
    notifyListeners();
  }

  // —— 打卡 / 评价 / 拉踩 ——
  Future<CheckinResult> checkIn(Spot spot) async {
    final result = await checkinService.verifyAndCheckin(
      spot: spot,
      fix: fix,
      alreadyChecked: isChecked(spot.id),
    );
    if (result.success && result.proof != null) {
      checkins[spot.id] = result.proof!;
      notifyListeners();
    }
    return result;
  }

  Future<bool> addReview(
      Spot spot, int stars, String text, List<String> photos) async {
    if (text.trim().length < 5) return false;

    // 在线：由服务端校验打卡凭证并写入 MySQL，评分同步更新
    if (online) {
      try {
        final remote = await backend.addReview(
          spotId: spot.id,
          stars: stars,
          text: text,
          photos: photos,
        );
        if (remote != null) {
          spot.reviews = <Review>[remote, ...spot.reviews];
          final count = spot.ratingCount;
          final next = (spot.rating * count + stars) / (count + 1);
          spot.rating = (next * 10).roundToDouble() / 10;
          spot.ratingCount = count + 1;
          myReviews++;
          notifyListeners();
          return true;
        }
      } catch (_) {
        // 后端不可用时落到本地兜底
      }
    }

    final proof = checkins[spot.id];
    if (proof == null) return false;
    reviewService.addReview(
      spot: spot,
      proof: proof,
      stars: stars,
      text: text,
      photos: photos,
    );
    myReviews++;
    notifyListeners();
    return true;
  }

  /// 返回 true 表示这一票刚刚触发了「自动隐藏」。
  /// 在线时以服务端事务结果为准（含 review_votes 去重与隐藏审计）。
  Future<bool> voteReview(Review review, {required bool down}) async {
    if (online) {
      try {
        final r = await backend.voteReview(review.id, down: down);
        review.likes = (r['likes'] as num?)?.toInt() ?? review.likes;
        review.dislikes =
            (r['dislikes'] as num?)?.toInt() ?? review.dislikes;
        review.serverHidden = r['hidden'] == true;
        final mine = down ? dislikedReviews : likedReviews;
        final other = down ? likedReviews : dislikedReviews;
        if (mine.contains(review.id)) {
          mine.remove(review.id);
        } else {
          other.remove(review.id);
          mine.add(review.id);
        }
        notifyListeners();
        return r['becameHidden'] == true;
      } catch (_) {
        // 落到本地兜底
      }
    }
    return _voteLocal(review, down: down);
  }

  bool _voteLocal(Review review, {required bool down}) {
    final mine = down ? dislikedReviews : likedReviews;
    final other = down ? likedReviews : dislikedReviews;
    final active = mine.contains(review.id);
    if (active) {
      mine.remove(review.id);
    } else {
      if (other.contains(review.id)) {
        other.remove(review.id);
        if (down) {
          review.likes = max(0, review.likes - 1);
        } else {
          review.dislikes = max(0, review.dislikes - 1);
        }
      }
      mine.add(review.id);
    }
    final becameHidden = reviewService.vote(
      review: review,
      down: down,
      active: active,
    );
    notifyListeners();
    return becameHidden;
  }

  void revealReview(String id) {
    revealedReviews.add(id);
    notifyListeners();
  }

  void foldReview(String id) {
    revealedReviews.remove(id);
    notifyListeners();
  }

  bool isRevealed(String id) => revealedReviews.contains(id);

  // —— 车位 / 收藏 ——
  Future<void> refreshParking(Spot spot) async {
    final info = await parkingRepository.fetch(spot.id);
    if (info != null) {
      spot.parking = info;
      notifyListeners();
    }
  }

  void toggleFavorite(String id) {
    final adding = !favorites.contains(id);
    if (adding) {
      favorites.add(id);
    } else {
      favorites.remove(id);
    }
    notifyListeners();
    if (online) _syncFavorite(id, adding);
  }

  Future<void> _syncFavorite(String id, bool add) async {
    try {
      await backend.syncFavorite(id, add: add);
    } catch (_) {
      // 收藏以本地状态为准，同步失败静默重试下一次操作
    }
  }

  void setApprovalNumber(String value) {
    approvalNumber = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _locationErrorSub?.cancel();
    locationService.dispose();
    poiService.dispose();
    authService.dispose();
    backend.dispose();
    super.dispose();
  }
}
