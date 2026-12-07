import '../models/models.dart';

/// 演示数据：12 处杭州西湖区周边的去处。
/// 生产环境由 PoiService 调高德 /v3/place/around 拉取真实 POI，
/// 再由 ParkingService 补齐「是否收费 / 实时余位」。
class MockData {
  MockData._();

  /// 未授权定位时的兜底位置（杭州市西湖区黄龙）。
  static const double defaultLat = 30.25981;
  static const double defaultLng = 120.12874;

  static const String _a = 'assets/images/';
  static const List<String> _galleryPool = [
    '${_a}lake.jpg',
    '${_a}meadow.jpg',
    '${_a}tea.jpg',
    '${_a}forest.jpg',
    '${_a}sunset.jpg',
    '${_a}night.jpg',
  ];

  static List<Spot> load() {
    final spots = <Spot>[
      Spot(
        id: 's1',
        name: '九溪烟树',
        type: SpotType.sight,
        free: true,
        priceLabel: '免费',
        latitude: 30.2010,
        longitude: 120.1060,
        address: '杭州市西湖区九溪路 18 号',
        openTime: '全天开放',
        description: '藏在西湖群山里的一段溪谷，一路踩着石板过九道溪，树影和水声都刚好。',
        tip: '雨后两天最好看，记得穿防滑鞋；山里信号偏弱，可提前离线地图。',
        image: '${_a}forest.jpg',
        tags: ['溪谷徒步', '拍照出片', '宠物友好'],
        facilities: ['公共卫生间', '步道', '小卖部', '宠物友好', '无门票'],
        rating: 4.8,
        ratingCount: 2341,
      ),
      Spot(
        id: 's2',
        name: '太子湾公园',
        type: SpotType.sight,
        free: true,
        priceLabel: '免费',
        latitude: 30.2280,
        longitude: 120.1360,
        address: '杭州市西湖区南山路 5-1 号',
        openTime: '全天开放 · 无需预约',
        description: '一大片可以随便躺的草坪，背后是山，前面是水，傍晚风起来的时候本地人比游客多。',
        tip: '周末草坪人多，想安静往里走到琵琶洲一侧。',
        image: '${_a}meadow.jpg',
        tags: ['大草坪', '看日落', '适合发呆'],
        facilities: ['公共卫生间', '大草坪', '便利店', '无障碍', '无门票'],
        rating: 4.7,
        ratingCount: 1896,
      ),
      Spot(
        id: 's3',
        name: '灵隐飞来峰',
        type: SpotType.sight,
        free: false,
        priceLabel: '¥45 起',
        latitude: 30.2410,
        longitude: 120.1010,
        address: '杭州市西湖区法云弄 1 号',
        openTime: '07:00 – 18:15',
        description: '山壁上几百尊石刻造像，苔痕和树根长在一起。光是沿溪走一圈就已经值回票价。',
        tip: '门票含飞来峰，灵隐寺需另购；建议早上 8 点前进园避开人潮。',
        image: '${_a}sunset.jpg',
        tags: ['石窟造像', '古寺', '需购票'],
        facilities: ['售票处', '公共卫生间', '讲解导览', '素食馆'],
        rating: 4.9,
        ratingCount: 4218,
      ),
      Spot(
        id: 's4',
        name: '西溪国家湿地公园',
        type: SpotType.sight,
        free: false,
        priceLabel: '¥80',
        latitude: 30.2690,
        longitude: 120.0650,
        address: '杭州市西湖区天目山路 518 号',
        openTime: '08:00 – 17:30',
        description: '坐一趟摇橹船穿过芦苇荡，水面很窄，两边全是鸟叫，随便挑一个入口都不会错。',
        tip: '部分外围绿堤免费开放，想省钱可以只走绿堤。',
        image: '${_a}lake.jpg',
        tags: ['摇橹船', '芦苇', '观鸟'],
        facilities: ['售票处', '游船', '公共卫生间', '餐饮', '停车场'],
        rating: 4.6,
        ratingCount: 3102,
      ),
      Spot(
        id: 's5',
        name: '龙井村茶园',
        type: SpotType.sight,
        free: true,
        priceLabel: '免费',
        latitude: 30.2260,
        longitude: 120.1080,
        address: '杭州市西湖区龙井村',
        openTime: '全天开放',
        description: '一层一层的茶垄顺着山势铺开，随便找条小路上去，十分钟就能俯瞰整片山谷。',
        tip: '采茶季（3–4 月）山路较挤，建议步行或搭乘接驳。',
        image: '${_a}tea.jpg',
        tags: ['茶垄', '山景', '农家茶'],
        facilities: ['茶室', '公共卫生间', '徒步道', '农家餐饮', '无门票'],
        rating: 4.5,
        ratingCount: 1287,
      ),
      Spot(
        id: 'c1',
        name: '云栖竹径·星空营地',
        type: SpotType.camp,
        free: false,
        priceLabel: '¥128 / 营位',
        latitude: 30.1980,
        longitude: 120.0880,
        address: '杭州市西湖区云栖路 8 号',
        openTime: '全天 · 需提前预约',
        description: '竹林边上的规整营位，每个位子带独立电源和桌椅，早上被鸟叫醒。',
        tip: '周末营位紧张，建议提前 1 天电话确认；22:00 后请保持安静。',
        image: '${_a}night.jpg',
        tags: ['可过夜', '有热水', '看星星'],
        facilities: ['可过夜', '24h 热水', '电源', '烧烤区', '公共卫浴'],
        overnight: true,
        rating: 4.8,
        ratingCount: 862,
        parking: ParkingInfo(available: 12, total: 30),
      ),
      Spot(
        id: 'c2',
        name: '九溪溪畔野营地',
        type: SpotType.camp,
        free: true,
        priceLabel: '免费',
        latitude: 30.2030,
        longitude: 120.1040,
        address: '杭州市西湖区九溪路溪畔空地',
        openTime: '全天 · 先到先得',
        description: '溪边一小块平整草地，没有管理员也没有设施，位子很少，去晚了大概率没地方。',
        tip: '无照明无水源，请自带一切并带走全部垃圾；雨后勿扎在近水处。',
        image: '${_a}forest.jpg',
        tags: ['野营', '溪水', '位子少'],
        facilities: ['可过夜', '无电源', '无卫生间', '自带水源', '请无痕露营'],
        overnight: true,
        rating: 4.3,
        ratingCount: 396,
        parking: ParkingInfo(available: 3, total: 8),
      ),
      Spot(
        id: 'c3',
        name: '龙坞茶园观景营地',
        type: SpotType.camp,
        free: false,
        priceLabel: '¥88 / 车',
        latitude: 30.1850,
        longitude: 120.0450,
        address: '杭州市西湖区龙坞镇上城埭村',
        openTime: '06:00 – 23:00',
        description: '正对茶园山谷的一排观景车位，早上云海起来的时候视野很好。',
        tip: '今日车位已满，可加入候补；限高 2.2 m，房车请提前确认。',
        image: '${_a}tea.jpg',
        tags: ['茶园日出', '车顶帐', '需预约'],
        facilities: ['可过夜', '饮用水', '公共卫生间', '限高 2.2m'],
        overnight: true,
        rating: 4.6,
        ratingCount: 541,
        parking: ParkingInfo(available: 0, total: 20),
      ),
      Spot(
        id: 'v1',
        name: '之江大桥桥下停车区',
        type: SpotType.van,
        free: true,
        priceLabel: '免费',
        latitude: 30.1750,
        longitude: 120.1050,
        address: '杭州市西湖区之江大桥北引桥下',
        openTime: '全天开放',
        description: '桥下大片硬化平地，遮雨挡晒，是床车圈子里口碑不错的免费过夜点。',
        tip: '靠内侧停放更安静；无电源无供水，请自备并带走垃圾。',
        image: '${_a}night.jpg',
        tags: ['床车过夜', '平坦', '有公厕'],
        facilities: ['可过夜', '公共卫生间', '平坦硬化', '遮雨', '不限高'],
        overnight: true,
        rating: 4.4,
        ratingCount: 733,
        parking: ParkingInfo(available: 26, total: 60),
      ),
      Spot(
        id: 'v2',
        name: '转塘服务区外侧停车区',
        type: SpotType.van,
        free: true,
        priceLabel: '免费',
        latitude: 30.1650,
        longitude: 120.0700,
        address: '杭州市西湖区转塘街道 320 国道旁',
        openTime: '全天开放',
        description: '晚上有照明，走两步就是 24 小时便利店和卫生间，属于省心型过夜点。',
        tip: '大货车夜间较多，建议停在远离主通道的里侧；勿在区内明火做饭。',
        image: '${_a}sunset.jpg',
        tags: ['床车过夜', '24h 便利店', '有照明'],
        facilities: ['可过夜', '24h 便利店', '公共卫生间', '夜间照明'],
        overnight: true,
        rating: 4.1,
        ratingCount: 418,
        parking: ParkingInfo(available: 8, total: 15),
      ),
      Spot(
        id: 'v3',
        name: '西溪印象城地面停车场',
        type: SpotType.van,
        free: false,
        priceLabel: '¥5 / 小时',
        latitude: 30.2800,
        longitude: 120.0450,
        address: '杭州市余杭区五常大道 1 号',
        openTime: '07:00 – 23:00',
        description: '白天逛完湿地过来歇脚、补给水都很方便，位子多，但晚上清场。',
        tip: '23:00 前需驶离；新能源车位在地下一层，地面无充电桩。',
        image: '${_a}meadow.jpg',
        tags: ['白天休整', '不可过夜', '商场配套'],
        facilities: ['不可过夜', '公共卫生间', '商场餐饮', '有监控'],
        overnight: false,
        rating: 4.0,
        ratingCount: 265,
        parking: ParkingInfo(available: 41, total: 120),
      ),
      Spot(
        id: 'c4',
        name: '铜鉴湖湖畔草坪营地',
        type: SpotType.camp,
        free: false,
        priceLabel: '¥68 / 车',
        latitude: 30.1550,
        longitude: 120.0550,
        address: '杭州市西湖区双浦镇铜鉴湖',
        openTime: '08:00 – 22:00',
        description: '湖边一整片缓坡草坪，日落方向正对水面，可以带狗。',
        tip: '湖边风大，天幕请加固；夜间 22:00 后禁止搭设新营位。',
        image: '${_a}lake.jpg',
        tags: ['湖景', '可带狗', '可过夜'],
        facilities: ['可过夜', '宠物友好', '公共卫生间', '饮用水'],
        overnight: true,
        rating: 4.5,
        ratingCount: 604,
        parking: ParkingInfo(available: 7, total: 25),
      ),
    ];

    for (var i = 0; i < spots.length; i++) {
      final s = spots[i];
      s.gallery = <String>[
        s.image,
        _galleryPool[(i + 1) % _galleryPool.length],
        _galleryPool[(i + 3) % _galleryPool.length],
      ];
      s.reviews = _makeReviews(s, i);
      s.distanceMeters = haversineMeters(
        defaultLat,
        defaultLng,
        s.latitude,
        s.longitude,
      );
    }
    return spots;
  }

  static const List<String> _sightText = [
    '临时起意来的，不做攻略反而最舒服。树影和水声都很好，走一圈刚好一个下午。',
    '实拍图没骗人，现场比照片还好看。人少的时候真能安安静静待很久。',
    '带狗来的，一路都有树荫。提醒一下：雨后石板有点滑，鞋要穿对。',
    '免费的宝藏地方，随手拍都出片。就是停车位紧张，建议早点来。',
    '下午四点的光最好，逆光拍水面特别漂亮，会想再来一次。',
  ];
  static const List<String> _campText = [
    '车位信息挺准的，到的时候还剩三个位子。夜里很安静，早上被鸟叫醒。',
    '地面平整，帐篷好扎，卫生间也干净。就是热水只到 23 点，注意时间。',
    '带娃来的，草坪够大跑得开。记得带足饮用水，现场补给点不多。',
    '免费的野营地就别要求太多，位置确实好，垃圾一定自己带走。',
    '凌晨起来看到了星空，值回票价，下次想试试工作日来。',
  ];
  static const List<String> _vanText = [
    '床车过夜实测：地面平、有照明、夜里不算吵，早上便利店买早饭很方便。',
    '按 App 的余位过来的，数字对得上。限高提醒很有用，房车差点白跑。',
    '桥下能挡雨这点太加分了，偶尔有货车经过，轻睡眠的带个耳塞。',
    '只是白天补觉，商场配套齐全，但晚上清场，别指望过夜。',
    '打卡完顺手评个五星，希望一直保持免费开放。',
  ];
  static const List<String> _names = [
    '阿岚', '在路上', '小满', '老周', '一只橘子',
    '山野来信', '柚子汽水', '慢慢走', '林间风', '十七',
  ];
  static const List<int> _colors = [
    0xFF5B8F72, 0xFFC98A5B, 0xFF6C86B8, 0xFF9B72B0,
    0xFF4E9B96, 0xFFC07171, 0xFF7E9B52,
  ];
  static const List<String> _dates = [
    '2 天前', '5 天前', '1 周前', '2 周前', '3 周前', '昨天',
  ];
  static const List<int> _stars = [5, 5, 4, 5, 3, 4, 5, 4];

  static List<Review> _makeReviews(Spot s, int i) {
    final pool = s.type == SpotType.sight
        ? _sightText
        : s.type == SpotType.camp
            ? _campText
            : _vanText;
    return List<Review>.generate(5, (k) {
      // 演示态：一条已因拉踩被隐藏，另一条只差 1 踩就会触发自动隐藏。
      final preHidden = i == 2 && k == 1;
      final oneVoteAway = i == 5 && k == 0;
      final likes = preHidden
          ? 9
          : oneVoteAway
              ? 14
              : 8 + ((i * 17 + k * 13) % 96);
      final dislikes = preHidden
          ? 34
          : oneVoteAway
              ? 19
              : (i * 5 + k * 3) % 12;
      return Review(
        id: '${s.id}-r$k',
        user: _names[(i * 2 + k) % _names.length],
        colorValue: _colors[(i + k) % _colors.length],
        text: pool[(i + k) % pool.length],
        dateLabel: _dates[(k + i) % _dates.length],
        stars: _stars[(i * 3 + k) % _stars.length],
        verified: (i + k) % 4 != 0,
        photos: (k == 0 || (k == 2 && i % 3 == 0))
            ? <String>[s.image, _galleryPool[(i + k + 1) % _galleryPool.length]]
            : <String>[],
        likes: likes,
        dislikes: dislikes,
      );
    });
  }
}
