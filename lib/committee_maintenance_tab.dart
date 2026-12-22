/*
 * committee_maintenance_tab.dart
 *
 * Committee fee ledger featuring a 3D collection progress gauge, tabular
 * collected vs pending totals, 3D flippable paid receipt cards, optional
 * transaction ID capture when marking paid, and single-unit or batch
 * ("All Families") bill generation.
 */

import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class CommitteeMaintenanceTab extends StatefulWidget {
  const CommitteeMaintenanceTab({super.key});

  @override
  State<CommitteeMaintenanceTab> createState() =>
      _CommitteeMaintenanceTabState();
}

class _CommitteeMaintenanceTabState extends State<CommitteeMaintenanceTab> {
  final _searchCtrl = TextEditingController();
  List<Maintenance> _records = [];
  List<Maintenance> _filtered = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _statusFilter = 'All';

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getMaintenance();
      if (mounted) {
        setState(() {
          _records = data;
          _applyFilter();
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ApiService.friendlyError(e);
          _loading = false;
        });
      }
    }
  }

  void _applyFilter() {
    final q = _search.toLowerCase();
    _filtered = _records.where((m) {
      final matchSearch = q.isEmpty ||
          m.houseno.toLowerCase().contains(q) ||
          (m.familyname ?? '').toLowerCase().contains(q);
      final matchStatus = _statusFilter == 'All' || m.status == _statusFilter;
      return matchSearch && matchStatus;
    }).toList();
  }

  Future<void> _markPaid(Maintenance m) async {
    final txnCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Mark as Paid'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirm payment of ₹${m.amount.toStringAsFixed(0)} for ${m.houseno} (${m.month} ${m.year})?',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: txnCtrl,
              decoration: const InputDecoration(
                labelText: 'Transaction / Receipt ID (optional)',
                hintText: 'e.g. UPI-482910',
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    final txnId = txnCtrl.text.trim();
    txnCtrl.dispose();
    if (confirm != true) return;
    try {
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await ApiService.updateMaintenance(m.id!, {
        'status': 'Paid',
        'paid_date': date,
        'transaction_id': txnId.isEmpty ? null : txnId,
      });
      await _load();
      if (mounted) {
        show3DSuccessDialog(
          context,
          title: 'Payment Recorded',
          subtitle:
              '${m.houseno} maintenance for ${m.month} ${m.year} is marked Paid.',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed: $e'),
            backgroundColor: context.griha.danger,
          ),
        );
      }
    }
  }

  void _showAddSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddMaintenanceSheet(
        months: _months,
        onAdded: _load,
      ),
    );
  }

  Future<void> _deleteRecord(Maintenance m) async {
    if (m.id == null) return;
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Maintenance Bill'),
        content: Text(
          'Delete ${m.houseno} bill for ${m.month} ${m.year} (₹${m.amount.toStringAsFixed(0)})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: g.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiService.deleteMaintenance(m.id!);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: g.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final pendingList = _records.where((m) => m.status != 'Paid').toList();
    final paidList = _records.where((m) => m.status == 'Paid').toList();
    final collectedAmt = paidList.fold<double>(0, (s, m) => s + m.amount);
    final pendingAmt = pendingList.fold<double>(0, (s, m) => s + m.amount);
    final ratio =
        _records.isEmpty ? 1.0 : paidList.length / _records.length;

    return Scaffold(
      backgroundColor: g.background,
      body: Column(
        children: [
          GrihaSearchHeader(
            controller: _searchCtrl,
            hintText: 'Search by house or family...',
            onChanged: (q) => setState(() {
              _search = q;
              _applyFilter();
            }),
            topContent: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: g.background,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g.surfaceBorder),
              ),
              child: Row(
                children: [
                  Radial3DGauge(
                    progress: ratio,
                    centerValue: '${(ratio * 100).round()}%',
                    centerLabel: 'Paid',
                    color: g.success,
                    size: 68,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Collected: ₹${collectedAmt.toStringAsFixed(0)}',
                          style: AppTheme.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: g.success,
                            ),
                          ),
                        ),
                        Text(
                          'Pending: ₹${pendingAmt.toStringAsFixed(0)}',
                          style: AppTheme.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: g.danger,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          children: [
                            _SummaryPill(
                              label: 'Pending',
                              count: pendingList.length,
                              color: g.danger,
                              bg: g.dangerBg,
                              onTap: () => setState(() {
                                _statusFilter = 'Pending';
                                _applyFilter();
                              }),
                            ),
                            _SummaryPill(
                              label: 'Paid',
                              count: paidList.length,
                              color: g.success,
                              bg: g.successBg,
                              onTap: () => setState(() {
                                _statusFilter = 'Paid';
                                _applyFilter();
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            filters: const ['All', 'Pending', 'Paid'],
            selectedFilter: _statusFilter,
            onFilterSelected: (s) => setState(() {
              _statusFilter = s;
              _applyFilter();
            }),
          ),
          Expanded(
            child: _loading
                ? const GrihaShimmerList(itemCount: 4, cardHeight: 96)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _error != null
                        ? GrihaErrorState(message: _error!, onRetry: _load)
                        : _filtered.isEmpty
                        ? const GrihaEmptyState(
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'No maintenance records',
                            subtitle:
                                'Tap Add Record below to bill a unit or all families.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(0, 8, 0, 112),
                            itemCount: _filtered.length,
                            itemBuilder: (_, i) {
                              final m = _filtered[i];
                              return Entrance3D(
                                index: i,
                                child: _CommitteeFeeCard(
                                  m: m,
                                  onMarkPaid: () => _markPaid(m),
                                  onDelete: () => _deleteRecord(m),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Record'),
      ),
    );
  }
}

class _CommitteeFeeCard extends StatelessWidget {
  final Maintenance m;
  final VoidCallback onMarkPaid;
  final VoidCallback onDelete;

  const _CommitteeFeeCard({
    required this.m,
    required this.onMarkPaid,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final isPaid = m.status == 'Paid';

    final front = Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isPaid ? g.successBg : g.dangerBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPaid ? Icons.verified_rounded : Icons.pending_rounded,
                color: isPaid ? g.success : g.danger,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${m.familyname ?? m.houseno} · ${m.houseno}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: g.textPrimary,
                    ),
                  ),
                  Text(
                    '${m.month} ${m.year} · ₹${m.amount.toStringAsFixed(0)}',
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12.5, color: g.textSecondary),
                    ),
                  ),
                  if (isPaid && m.paidDate != null)
                    Text(
                      'Paid on ${m.paidDate} · Tap to flip',
                      style: TextStyle(fontSize: 11, color: g.success),
                    ),
                ],
              ),
            ),
            if (!isPaid) ...[
              IconButton(
                tooltip: 'Delete bill',
                icon: Icon(Icons.delete_outline_rounded,
                    size: 19, color: g.danger),
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
              ),
              ElevatedButton(
                onPressed: onMarkPaid,
                style: ElevatedButton.styleFrom(
                  backgroundColor: g.success,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: const Text('Mark Paid', style: TextStyle(fontSize: 11.5)),
              ),
            ] else
              GrihaStatusBadge(
                label: 'PAID',
                color: g.success,
                background: g.successBg,
              ),
          ],
        ),
      ),
    );

    if (!isPaid) return front;

    final back = Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: g.infoBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.receipt_long_rounded, color: g.info, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Receipt · ${m.houseno} (${m.month} ${m.year})',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: g.textPrimary,
                    ),
                  ),
                  Text(
                    'Txn: ${(m.transactionId != null && m.transactionId!.isNotEmpty) ? m.transactionId : 'Cash / Desk'}',
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12, color: g.textSecondary),
                    ),
                  ),
                  Text(
                    'Settled ${m.paidDate ?? ''}',
                    style: TextStyle(fontSize: 11, color: g.success),
                  ),
                ],
              ),
            ),
            Icon(Icons.flip_to_front_rounded, size: 18, color: g.textSecondary),
          ],
        ),
      ),
    );

    return FlipCard3D(front: front, back: back);
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final Color bg;
  final VoidCallback onTap;

  const _SummaryPill({
    required this.label,
    required this.count,
    required this.color,
    required this.bg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              style: AppTheme.tabular(
                TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(color: color, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

class _AddMaintenanceSheet extends StatefulWidget {
  final List<String> months;
  final VoidCallback onAdded;

  const _AddMaintenanceSheet({
    required this.months,
    required this.onAdded,
  });

  @override
  State<_AddMaintenanceSheet> createState() => _AddMaintenanceSheetState();
}

class _AddMaintenanceSheetState extends State<_AddMaintenanceSheet> {
  final _houseCtrl = TextEditingController();
  final _amountCtrl = TextEditingController(text: '1500');
  late String _month;
  late String _year;
  bool _saving = false;
  bool _batchAll = false;
  List<MemberWithFamily> _members = [];

  @override
  void initState() {
    super.initState();
    _month = widget.months[DateTime.now().month - 1];
    _year = DateTime.now().year.toString();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final data = await ApiService.getAllDetails();
      if (mounted) setState(() => _members = data);
    } catch (_) {}
  }

  @override
  void dispose() {
    _houseCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid positive amount')),
      );
      return;
    }
    if (!_batchAll && _houseCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a house number')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (_batchAll) {
        final result = await ApiService.addMaintenanceBulk({
          'month': _month,
          'year': _year,
          'amount': amount,
        });
        final created = result['created'] as int? ?? 0;
        final skipped = result['skipped'] as int? ?? 0;
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onAdded();
        show3DSuccessDialog(
          context,
          title: 'Batch Billing Complete',
          subtitle: created > 0
              ? 'Generated $created bill${created == 1 ? '' : 's'} for $_month $_year ($skipped skipped).'
              : 'All households were already billed for $_month $_year.',
        );
      } else {
        await ApiService.addMaintenance({
          'houseno': _houseCtrl.text.trim().toUpperCase(),
          'month': _month,
          'year': _year,
          'amount': amount,
        });
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onAdded();
        show3DSuccessDialog(
          context,
          title: 'Record Added',
          subtitle:
              'Added ₹${amount.toStringAsFixed(0)} due for ${_houseCtrl.text.trim().toUpperCase()}.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: context.griha.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final years = [
      '${DateTime.now().year - 1}',
      '${DateTime.now().year}',
      '${DateTime.now().year + 1}',
    ];

    return Container(
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: g.surfaceBorder),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: g.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add Maintenance Record',
              style: AppTheme.display(context, size: 19),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _batchAll,
              onChanged: (v) => setState(() => _batchAll = v),
              title: const Text(
                'Generate for all registered families',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Skips houses already billed for $_month $_year',
                style: TextStyle(fontSize: 11.5, color: g.textSecondary),
              ),
            ),
            const SizedBox(height: 8),
            if (!_batchAll) ...[
              Autocomplete<MemberWithFamily>(
                optionsBuilder: (val) {
                  if (val.text.isEmpty) return const Iterable.empty();
                  return _members.where(
                    (m) =>
                        m.houseno
                            .toLowerCase()
                            .contains(val.text.toLowerCase()) ||
                        m.familyname
                            .toLowerCase()
                            .contains(val.text.toLowerCase()),
                  );
                },
                displayStringForOption: (m) => '${m.houseno} – ${m.familyname}',
                onSelected: (m) => _houseCtrl.text = m.houseno,
                fieldViewBuilder: (_, ctrl, focus, __) => TextField(
                  controller: ctrl,
                  focusNode: focus,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (v) => _houseCtrl.text = v,
                  decoration: InputDecoration(
                    labelText: 'House Number',
                    prefixIcon: Icon(Icons.home_rounded, color: g.primary),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Month',
                      isDense: true,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _month,
                        isDense: true,
                        items: widget.months
                            .map(
                              (m) => DropdownMenuItem(
                                value: m,
                                child: Text(m,
                                    style: const TextStyle(fontSize: 13)),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _month = v!),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Year',
                      isDense: true,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _year,
                        isDense: true,
                        items: years
                            .map(
                              (y) => DropdownMenuItem(value: y, child: Text(y)),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _year = v!),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Amount (₹)',
                prefixIcon:
                    Icon(Icons.currency_rupee_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(_batchAll ? 'Generate Bills' : 'Add Record'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
