import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../data/repositories/providers.dart';
import '../deliveries/quick_delivery_sheet.dart';

class QrScreen extends ConsumerStatefulWidget {
  const QrScreen({super.key});

  @override
  ConsumerState<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends ConsumerState<QrScreen> {
  bool _handled = false;
  DateTime? _lastUnknownSnackAt;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final customers = ref.read(customersProvider).valueOrNull ?? [];
    final match = customers.where((c) => c.qrCodeId == raw || c.id == raw).firstOrNull;
    if (match != null) {
      _handled = true;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => QuickDeliverySheet(customer: match),
      ).whenComplete(() => _handled = false);
    } else {
      // The camera reports every frame; show the "unknown QR" message at most
      // once every 3 seconds instead of queueing one per frame.
      final now = DateTime.now();
      final last = _lastUnknownSnackAt;
      if (last == null || now.difference(last) > const Duration(seconds: 3)) {
        _lastUnknownSnackAt = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('No customer found for QR: $raw')),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider).valueOrNull ?? [];
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('QR Scanner & Tags'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.qr_code_scanner), text: 'Scan QR'),
              Tab(icon: Icon(Icons.qr_code_2), text: 'Customer QRs'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            Stack(
              children: [
                MobileScanner(onDetect: _onDetect),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Point camera at a customer QR tag to log delivery instantly.',
                      style: TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: customers.length,
              itemBuilder: (_, i) {
                final c = customers[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: QrImageView(data: c.qrCodeId, size: 52),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(c.qrCodeId),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
