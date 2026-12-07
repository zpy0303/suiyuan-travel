import 'package:amap_flutter_base/amap_flutter_base.dart';
import 'package:amap_flutter_map/amap_flutter_map.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/amap_config.dart';
import '../config/app_theme.dart';
import '../data/mock_data.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import 'detail_screen.dart';

/// 高德地图页：真实 AMapWidget + Marker 覆盖物 + 底部点位卡片。
/// 未配置高德 Key 时展示占位说明，避免出现白屏却不知原因。
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  AMapController? _mapController;
  String? _selectedId;

  void _onMapCreated(AMapController controller) {
    _mapController = controller;
    _readApprovalNumber(controller);
  }

  Future<void> _readApprovalNumber(AMapController controller) async {
    try {
      final number = await controller.getMapContentApprovalNumber();
      if (number != null && number.isNotEmpty && mounted) {
        context.read<AppState>().setApprovalNumber(number);
      }
    } catch (_) {
      // 审图号读取失败不影响使用；合规展示已在「我的」页兜底
    }
  }

  Set<Marker> _markers(List<Spot> spots) {
    return spots.take(12).map((Spot s) {
      final full = s.parking?.isFull ?? false;
      final hue = full
          ? BitmapDescriptor.hueRed
          : s.type == SpotType.sight
              ? BitmapDescriptor.hueAzure
              : s.type == SpotType.camp
                  ? BitmapDescriptor.hueGreen
                  : BitmapDescriptor.hueViolet;
      final label = s.parking != null
          ? (full ? '车位已满' : '余位 ${s.parking!.available}')
          : s.type.label;
      return Marker(
        position: LatLng(s.latitude, s.longitude),
        icon: BitmapDescriptor.defaultMarkerWithHue(hue),
        infoWindow: InfoWindow(title: s.name, snippet: '$label · ${s.distanceLabel}'),
        onTap: (String markerId) => setState(() => _selectedId = s.id),
      );
    }).toSet();
  }

  void _open(Spot spot) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (BuildContext context) => DetailScreen(spotId: spot.id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final spots = state.filtered;
    final center = state.fix;
    final centerLat = center?.latitude ?? MockData.defaultLat;
    final centerLng = center?.longitude ?? MockData.defaultLng;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text('周边 ${AmapConfig.defaultSearchRadiusMeters ~/ 1000} km',
                          style: TextStyle(fontSize: 11, color: AppColors.sub)),
                      const SizedBox(height: 3),
                      Text(
                        center == null
                            ? '附近去处地图'
                            : '${center.placeLabel} · 附近去处',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () {
                      if (_mapController != null) {
                        _mapController!.moveCamera(CameraUpdate.newLatLngZoom(
                            LatLng(centerLat, centerLng), 12.0));
                      }
                    },
                    icon: const Icon(Icons.my_location, color: AppColors.green),
                    style: IconButton.styleFrom(backgroundColor: Colors.white),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 380,
                  width: double.infinity,
                  child: Stack(
                    children: <Widget>[
                      if (!AmapConfig.isMapKeyConfigured)
                        _keyPlaceholder()
                      else
                        AMapWidget(
                          apiKey: AmapConfig.mapApiKey,
                          privacyStatement: AmapConfig.privacyStatement,
                          initialCameraPosition: CameraPosition(
                            target: LatLng(centerLat, centerLng),
                            zoom: 11.5,
                          ),
                          markers: _markers(spots),
                          onMapCreated: _onMapCreated,
                        ),
                      const Positioned(
                        right: 10,
                        top: 10,
                        child: _Legend(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: SectionTitle(
                '点位速览',
                trailing: Text('${spots.length} 个点位 · 点击标记或卡片',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.faint)),
              ),
            ),
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: spots.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (BuildContext context, int i) =>
                    _MiniSpotCard(
                  spot: spots[i],
                  selected: _selectedId == spots[i].id,
                  onTap: () {
                    setState(() => _selectedId = spots[i].id);
                    _open(spots[i]);
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _keyPlaceholder() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFFE8F1E8), Color(0xFFDCE9DE)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const <Widget>[
              Icon(Icons.map_outlined, size: 42, color: AppColors.green2),
              SizedBox(height: 12),
              Text('高德地图待接入',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.green)),
              SizedBox(height: 8),
              Text(
                '定位已切换为手机系统定位，不受影响；\n底图需要高德 Key：填入 Android / iOS Key\n后重新编译即可显示真实地图与点位。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.7, color: AppColors.sub),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.94),
        borderRadius: BorderRadius.circular(11),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _LegendRow(color: Color(0xFF3B7EA1), label: '景点'),
          SizedBox(height: 5),
          _LegendRow(color: Color(0xFF4E8B4A), label: '露营地'),
          SizedBox(height: 5),
          _LegendRow(color: Color(0xFF8263AC), label: '床车地'),
          SizedBox(height: 5),
          _LegendRow(color: AppColors.red, label: '已满位'),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.sub)),
      ],
    );
  }
}

class _MiniSpotCard extends StatelessWidget {
  const _MiniSpotCard({
    required this.spot,
    required this.selected,
    required this.onTap,
  });

  final Spot spot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 242,
        height: 100,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? AppColors.green : AppColors.line,
              width: selected ? 1.6 : 1),
        ),
        child: Row(
          children: <Widget>[
            SpotImage(spot: spot, height: 84, width: 66),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(spot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Row(
                    children: <Widget>[
                      StarRating(value: spot.rating, size: 11),
                      const SizedBox(width: 4),
                      Text(spot.rating.toStringAsFixed(1),
                          style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.gold)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${spot.distanceLabel} · ${spot.costBadge}',
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.sub)),
                  const SizedBox(height: 5),
                  TagBadge(
                      label: spot.type.label,
                      color: Color(spot.type.colorValue),
                      fontSize: 9),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
