import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/providers.dart';

class MapScreen extends ConsumerWidget {
  const MapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vendor = ref.watch(vendorProvider).valueOrNull;
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    final todayKey = AppFormatters.dateKey(DateTime.now());
    final todayDeliveredIds = (ref.watch(deliveriesProvider).valueOrNull ?? [])
        .where((d) => d.dateKey == todayKey)
        .map((d) => d.customerId)
        .toSet();

    final mappedCustomers = customers.where((c) => c.lat != null && c.lng != null).toList();
    final unmappedCount = customers.length - mappedCustomers.length;

    final markers = <Marker>{
      if (vendor != null)
        Marker(
          markerId: const MarkerId('vendor_home'),
          position: LatLng(vendor.lat, vendor.lng),
          infoWindow: InfoWindow(title: vendor.businessName, snippet: 'Plant / Depot'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        ),
      for (final c in mappedCustomers)
        Marker(
          markerId: MarkerId(c.id),
          position: LatLng(c.lat!, c.lng!),
          infoWindow: InfoWindow(
            title: c.name,
            snippet: '${c.totalJarsInUse} jars • Due ${AppFormatters.currency(c.dueAmount)}',
            onTap: () {
              final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${c.lat},${c.lng}');
              launchUrl(uri, mode: LaunchMode.externalApplication);
            },
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            !c.isActive
                ? BitmapDescriptor.hueViolet
                : (todayDeliveredIds.contains(c.id)
                    ? BitmapDescriptor.hueGreen
                    : BitmapDescriptor.hueOrange),
          ),
        ),
    };

    final LatLng center;
    if (vendor != null) {
      center = LatLng(vendor.lat, vendor.lng);
    } else if (mappedCustomers.isNotEmpty) {
      center = LatLng(mappedCustomers.first.lat!, mappedCustomers.first.lng!);
    } else {
      center = const LatLng(20.9374, 77.7796);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Delivery Map')),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Text('🔵 Plant'),
                Text('🟠 Pending'),
                Text('🟢 Delivered'),
                Text('🟣 Inactive'),
              ],
            ),
          ),
          if (unmappedCount > 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.amber.shade50,
              child: Text(
                '$unmappedCount customer(s) skipped (no GPS location captured yet).',
                style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: center, zoom: 13.5),
              markers: markers,
              myLocationEnabled: false,
            ),
          ),
        ],
      ),
    );
  }
}
