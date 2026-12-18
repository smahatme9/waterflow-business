import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone_validator.dart';
import '../../core/widgets/empty_state.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/enums.dart';
import '../../data/repositories/providers.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';
  bool _onlyDue = false;
  String? _groupFilter;

  Future<void> _importFromContacts() async {
    try {
      if (!await FlutterContacts.requestPermission(readonly: true)) return;
      final contact = await FlutterContacts.openExternalPick();
      if (contact == null || !mounted) return;
      final id = 'cust_${DateTime.now().millisecondsSinceEpoch}';
      final rawPhone = contact.phones.isNotEmpty ? contact.phones.first.number : '';
      final digits = PhoneValidator.last10Digits(rawPhone);
      final pin = '${1000 + Random().nextInt(9000)}';

      // Reject duplicates across BOTH staff and customers in this plant (BUG-08)
      if (digits.length == 10) {
        final repo = ref.read(waterRepositoryProvider);
        final staffList = await repo.getStaff();
        final customerList = await repo.getCustomers();
        final dupError = PhoneValidator.findPlantDuplicate(
          phone: digits,
          staffList: staffList,
          customerList: customerList,
        );
        if (dupError != null) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(backgroundColor: AppTheme.dangerRed, content: Text(dupError)),
            );
          }
          return;
        }
      }

      String authUid = '';
      if (digits.length == 10) {
        try {
          authUid = await ref.read(accountProvisionServiceProvider).provisionStaffOrCustomer(
                role: UserRole.customer,
                vendorId: ref.read(activeVendorIdProvider),
                refId: id,
                phone: digits,
                pin: pin,
                active: true,
                isDemo: ref.read(demoModeProvider),
              );
        } catch (_) {
          // Still import customer record even if phone already belongs to another account
        }
      }

      await ref.read(waterRepositoryProvider).saveCustomer(
            CustomerModel(
              id: id,
              name: contact.displayName,
              phone: digits.length == 10 ? digits : rawPhone,
              address: 'Imported from Contacts',
              qrCodeId: 'WF-$id',
              pin: pin,
              loginEnabled: authUid.isNotEmpty,
              authUid: authUid,
            ),
          );
      triggerRefresh(ref);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              authUid.isNotEmpty
                  ? 'Imported ${contact.displayName} (Login PIN: $pin)'
                  : 'Imported ${contact.displayName}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Contact import unavailable: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersProvider);
    final groups = ref.watch(groupsProvider).valueOrNull ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          IconButton(
            icon: const Icon(Icons.contact_phone_outlined),
            tooltip: 'Import from Contacts',
            onPressed: _importFromContacts,
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => context.push('/qr'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/customers/new'),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Customer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search by name, phone, or area...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v.toLowerCase()),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('Due Only'),
                        selected: _onlyDue,
                        onSelected: (v) => setState(() => _onlyDue = v),
                      ),
                      const SizedBox(width: 8),
                      for (final g in groups) ...[
                        FilterChip(
                          label: Text(g.name),
                          selected: _groupFilter == g.id,
                          onSelected: (v) => setState(() => _groupFilter = v ? g.id : null),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: customersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (all) {
                final filtered = all.where((c) {
                  if (_onlyDue && c.dueAmount <= 0) return false;
                  if (_groupFilter != null && c.groupId != _groupFilter) return false;
                  if (_query.isNotEmpty) {
                    return c.name.toLowerCase().contains(_query) ||
                        c.phone.toLowerCase().contains(_query) ||
                        c.address.toLowerCase().contains(_query);
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return const EmptyState(
                    icon: Icons.people_outline,
                    title: 'No matching customers',
                    message: 'Try clearing filters or tap Add Customer.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final c = filtered[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: c.isActive ? AppTheme.primaryBlue.withOpacity(0.12) : Colors.grey.shade200,
                          child: Icon(Icons.person, color: c.isActive ? AppTheme.primaryBlue : Colors.grey),
                        ),
                        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${c.address} • Jars: ${c.totalJarsInUse}'),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              AppFormatters.currency(c.dueAmount.abs()),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: c.dueAmount > 0 ? AppTheme.dangerRed : AppTheme.successGreen,
                              ),
                            ),
                            Text(
                              c.dueAmount > 0 ? 'Due' : (c.dueAmount < 0 ? 'Advance' : 'Clear'),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                        onTap: () => context.push('/customers/${c.id}'),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
