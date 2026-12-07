import 'dart:math' as math;

/// 去处类型：景点 / 露营地 / 床车休息地
enum SpotType { sight, camp, van }

extension SpotTypeX on SpotType {
  String get label {
    switch (this) {
      case SpotType.sight:
        return '景点';
      case SpotType.camp:
        return '露营地';
      case SpotType.van:
        return '床车休息地';
    }
  }

  int get colorValue {
    switch (this) {
      case SpotType.sight:
        return 0xFF3B7EA1;
      case SpotType.camp:
        return 0xFF4E8B4A;
      case SpotType.van:
        return 0xFF8263AC;
    }
  }
}

enum CostMode { all, freeOnly, paidOnly }
enum SortMode { rating, distance, random }

/// 实时停车位。高德 POI 不提供余位，数据来自自有后端 / 场地方 IoT / 众包上报。
class ParkingInfo {
  int available;
  final int total;
  DateTime updatedAt;

  ParkingInfo({
    required this.available,
    required this.total,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  bool get isFull => available <= 0;
  double get ratio => total <= 0 ? 0 : (available / total).clamp(0.0, 1.0);

  String get updatedLabel {
    final diff = DateTime.now().difference(updatedAt);
    if (diff.inSeconds < 60) return '刚刚更新';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前更新';
    return '${diff.inHours} 小时前更新';
  }
}

/// 评价自动隐藏规则：踩数达阈值，且踩数明显不输给赞数，才判定「多数人认为不实」。
/// 双条件可防止高赞评价被少数账号恶意刷掉。
class ReviewPolicy {
  ReviewPolicy._();
  static const int hideThreshold = 20;
  static const double hideRatio = 0.8;
}

class Review {
  final String id;
  final String user;
  final int colorValue;
  final String text;
  final String dateLabel;
  final int stars;
  final bool verified;
  final List<String> photos;
  int likes;
  int dislikes;
  bool mine;

  /// 服务端已判定「多人反馈不实」并折叠；本地规则之外的最高优先级。
  bool serverHidden;

  Review({
    required this.id,
    required this.user,
    required this.colorValue,
    required this.text,
    required this.dateLabel,
    required this.stars,
    required this.verified,
    this.photos = const [],
    this.likes = 0,
    this.dislikes = 0,
    this.mine = false,
    this.serverHidden = false,
  });

  bool get isHidden =>
      serverHidden ||
      (dislikes >= ReviewPolicy.hideThreshold &&
          dislikes >= likes * ReviewPolicy.hideRatio);
}

class FilterOptions {
  SpotType? type;
  CostMode cost;
  bool parkingOnly;
  bool hideFull;

  /// 抽签半径（km）。null 表示「不限范围」——不能再用一个大数字冒充不限，
  /// 否则权重里的距离衰减会把远处的点位压得几乎抽不到。
  double? maxDistanceKm;

  FilterOptions({
    this.type,
    this.cost = CostMode.all,
    this.parkingOnly = false,
    this.hideFull = false,
    this.maxDistanceKm,
  });

  /// 预设半径档位，供抽签页与设置页共用。
  static const List<double?> radiusPresets = <double?>[
    1,
    2,
    5,
    10,
    null, // 不限
  ];

  bool get unlimitedRadius => maxDistanceKm == null;

  /// 权重计算用的参照半径：不限范围时按 50km 做衰减基准。
  double get effectiveMaxKm => maxDistanceKm ?? 50;

  String get radiusLabel =>
      maxDistanceKm == null ? '不限范围' : '${maxDistanceKm!.round()}km 内';

  String get radiusShortLabel =>
      maxDistanceKm == null ? '不限' : '${maxDistanceKm!.round()}km';

  /// 半径是否命中某个预设档位（用于 chip 选中态）。
  bool matchesRadius(double? preset) {
    if (preset == null) return maxDistanceKm == null;
    return maxDistanceKm != null &&
        (maxDistanceKm! - preset).abs() < 0.001;
  }
}

/// 高德定位插件回调归一化后的定位结果。
/// 所有字段都来自设备真实定位，打卡前服务端会重新校验，客户端不自证。
class LocationFix {
  final double latitude;
  final double longitude;
  final double accuracy;
  final double speed;
  final String address;
  final String city;
  final String district;
  final String locationTime;
  final String locationType;
  final DateTime receivedAt;
  final bool coarseLike;

  LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.speed,
    required this.address,
    required this.city,
    required this.district,
    required this.locationTime,
    required this.locationType,
    required this.receivedAt,
    this.coarseLike = false,
  });

  String get placeLabel {
    final d = district.isNotEmpty ? district : city;
    return d.isEmpty ? '当前位置' : d;
  }

  String get coordinateLabel =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  Map<String, dynamic> toJson() => {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'speed': speed,
        'address': address,
        'city': city,
        'district': district,
        'locationTime': locationTime,
        'locationType': locationType,
        // 客户端时间仅供排查，服务端不采信，以服务端可信时间为准
        'clientTimestamp': receivedAt.toIso8601String(),
        'coarseLike': coarseLike,
      };
}

/// 服务端核验通过后下发的打卡凭证，是评价与评分的唯一依据。
class CheckinProof {
  final String spotId;
  final String code;
  final DateTime createdAt;
  final double deviationMeters;

  const CheckinProof({
    required this.spotId,
    required this.code,
    required this.createdAt,
    required this.deviationMeters,
  });

  String get timeLabel =>
      '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
}

class CheckinResult {
  final bool success;
  final String message;
  final double? distanceMeters;
  final CheckinProof? proof;
  final bool serverVerified;

  const CheckinResult({
    required this.success,
    required this.message,
    this.distanceMeters,
    this.proof,
    this.serverVerified = false,
  });
}

class Spot {
  final String id;
  final String name;
  final SpotType type;
  final bool free;
  final String priceLabel;
  final double latitude;
  final double longitude;
  final String address;
  final String openTime;
  final String description;
  final String tip;
  final String image;
  final bool imageIsAsset;
  final List<String> tags;
  final List<String> facilities;
  List<String> gallery;
  final bool? overnight;

  // 以下字段会随业务变化
  double rating;
  int ratingCount;
  ParkingInfo? parking;
  List<Review> reviews;
  double? distanceMeters;

  Spot({
    required this.id,
    required this.name,
    required this.type,
    required this.free,
    required this.priceLabel,
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.openTime,
    required this.description,
    required this.tip,
    required this.image,
    this.imageIsAsset = true,
    required this.tags,
    required this.facilities,
    this.gallery = const [],
    this.overnight,
    required this.rating,
    required this.ratingCount,
    this.parking,
    List<Review>? reviews,
  }) : reviews = reviews ?? <Review>[];

  String get costBadge => free ? '免费' : priceLabel;
  bool get hasParking => parking != null;
  double get distanceKm => (distanceMeters ?? 0) / 1000;

  String get distanceLabel => distanceMeters == null
      ? '距离未知'
      : distanceKm < 1
          ? '${distanceMeters!.round()} m'
          : '${distanceKm.toStringAsFixed(1)} km';

  int get driveMinutes =>
      ((distanceKm * 2.6).round()).clamp(3, 120).toInt();
}

/// Haversine 球面距离，单位米。客户端仅用于展示与预检，判定以服务端为准。
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371008.8;
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dp = (lat2 - lat1) * math.pi / 180;
  final dl = (lon2 - lon1) * math.pi / 180;
  final a = math.sin(dp / 2) * math.sin(dp / 2) +
      math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// 登录用户。游客（设备号建号）也用它表示，靠 [isGuest] 区分。
class AuthUser {
  final int id;
  final String nickname;
  final String? username; // 自定义账号名
  final String? phone; // 已脱敏，如 138****1111
  final String avatarColor;
  final int reputation;
  final bool isGuest;
  final String accountType; // phone | username | guest
  final bool phoneVerified;

  const AuthUser({
    required this.id,
    required this.nickname,
    this.username,
    this.phone,
    this.avatarColor = '#5B8F72',
    this.reputation = 100,
    this.isGuest = false,
    this.accountType = 'guest',
    this.phoneVerified = false,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final String? username = json['username']?.toString();
    final String? phone = json['phone']?.toString();
    return AuthUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      nickname: json['nickname']?.toString() ?? '随缘旅人',
      username: (username == null || username.isEmpty) ? null : username,
      phone: (phone == null || phone.isEmpty) ? null : phone,
      avatarColor: json['avatarColor']?.toString() ?? '#5B8F72',
      reputation: (json['reputation'] as num?)?.toInt() ?? 100,
      isGuest: json['isGuest'] == true || (username == null && phone == null),
      accountType: json['accountType']?.toString() ??
          (phone != null ? 'phone' : (username != null ? 'username' : 'guest')),
      phoneVerified: json['phoneVerified'] == true,
    );
  }

  /// 游客没有账号标识，只显示昵称
  bool get hasAccount => !isGuest && (phone != null || username != null);

  /// 账号展示：手机号优先，其次账号名
  String get accountLabel {
    if (phone != null) return phone!;
    if (username != null) return username!;
    return '游客账号';
  }

  String get accountTypeLabel => switch (accountType) {
        'phone' => '手机号账号',
        'username' => '账号名账号',
        _ => '游客模式',
      };

  /// 头像文字：昵称首字（按 rune 取，避免截断 emoji / 生僻字）
  String get avatarLetter => nickname.isEmpty
      ? '缘'
      : String.fromCharCode(nickname.runes.first);

  AuthUser copyWith({String? nickname}) => AuthUser(
        id: id,
        nickname: nickname ?? this.nickname,
        username: username,
        phone: phone,
        avatarColor: avatarColor,
        reputation: reputation,
        isGuest: isGuest,
        accountType: accountType,
        phoneVerified: phoneVerified,
      );
}
