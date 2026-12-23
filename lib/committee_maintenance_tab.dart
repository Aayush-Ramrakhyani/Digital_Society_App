/*
 * committee_maintenance_tab.dart
 *
 * Committee Finance & Maintenance center featuring two views:
 *   1. Dues Ledger: collection gauge, pending/verifying/paid filters,
 *      Approve/Reject actions for resident-submitted UTRs, 3D flippable paid
 *      receipts, atomic bulk billing, CSV ledger export, and Society Settings.
 *   2. Expenses & Balance: net cash balance card, category spend breakdown,
 *      and Society Expense CRUD.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class CommitteeMaintenanceTab extends StatefulWidget {
  final MemberCredential? member;
  const CommitteeMaintenanceTab({super.key, this.member});

  @override
  State<CommitteeMaintenanceTab> createState() =>
      _CommitteeMaintenanceTabState();
}

class _CommitteeMaintenanceTabState extends State<CommitteeMaintenanceTab> {
  final _searchCtrl = TextEditingController();
  bool get _canManageFinance => widget.member?.canManageFinance ?? true;
  List<Maintenance> _records = [];
  List<Maintenance> _filtered = [];
  List<SocietyExpense> _expenses = [];
  FinanceSummary? _summary;
  SocietySettings _settings = const SocietySettings();

  bool _loading = true;
  String? _error;
  String _search = '';
  String _statusFilter = 'All';
  int _section = 0; // 0 = Dues Ledger, 1 = Expenses & Balance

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
      final results = await Future.wait([
        ApiService.getMaintenance(),
        ApiService.getExpenses(),
        ApiService.getFinanceSummary(),
        ApiService.getSettings().catchError((_) => const SocietySettings()),
      ]);
      if (mounted) {
        setState(() {
          _records = results[0] as List<Maintenance>;
          _expenses = results[1] as List<SocietyExpense>;
          _summary = results[2] as FinanceSummary;
          _settings = results[3] as SocietySettings;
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
    final txnCtrl = TextEditingController(text: m.transactionId ?? '');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(m.status == 'Verifying' ? 'Approve Payment' : 'Mark as Paid'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirm payment of ₹${m.amount.toStringAsFixed(0)} for ${m.houseno} (${m.month} ${m.year})?',
            ),
            if (m.paymentNote != null && m.paymentNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Resident note: ${m.paymentNote}',
                style: TextStyle(fontSize: 12, color: context.griha.info),
              ),
            ],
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
            child: const Text('Approve & Mark Paid'),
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

  Future<void> _rejectVerifying(Maintenance m) async {
    try {
      await ApiService.updateMaintenance(m.id!, {'status': 'Pending'});
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Returned ${m.houseno} bill back to Pending'),
          ),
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

  Future<void> _exportCsv() async {
    try {
      final csv = await ApiService.exportMaintenanceCsv();
      if (!mounted) return;
      final g = context.griha;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.72,
          ),
          decoration: BoxDecoration(
            color: g.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: g.surfaceBorder),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
              Row(
                children: [
                  Text('CSV Ledger Export',
                      style: AppTheme.display(context, size: 18)),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: csv));
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('CSV copied to clipboard!')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy CSV'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: g.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: g.surfaceBorder),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      csv,
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 11.5, color: g.textPrimary),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: ${ApiService.friendlyError(e)}'),
            backgroundColor: context.griha.danger,
          ),
        );
      }
    }
  }

  void _openSettingsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SocietySettingsSheet(
        initial: _settings,
        onSaved: _load,
      ),
    );
  }

  void _showAddSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddMaintenanceSheet(
        months: _months,
        defaultFee: _settings.defaultMonthlyFee,
        onAdded: _load,
      ),
    );
  }

  void _showAddExpenseSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddExpenseSheet(onAdded: _load),
    );
  }

  Future<void> _applyLatePenalties() async {
    final g = context.griha;
    try {
      final res = await ApiService.applyLatePenalties();
      await _load();
      if (!mounted) return;
      final updated = (res['updated'] as num?)?.toInt() ?? 0;
      final added = (res['total_penalty_added'] as num?)?.toDouble() ?? 0;
      show3DSuccessDialog(
        context,
        title: updated > 0 ? 'Penalties Applied' : 'No Overdue Bills',
        subtitle: updated > 0
            ? 'Added ₹${added.toStringAsFixed(0)} in late fees across $updated bill${updated == 1 ? '' : 's'}.'
            : 'No unpaid bills past the ${_settings.graceDays}-day grace period.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: g.danger,
        ),
      );
    }
  }

  Future<void> _waivePenalty(Maintenance m) async {
    if (m.id == null) return;
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Waive Late Fee?'),
        content: Text(
          'Waive ₹${m.penaltyAmount.toStringAsFixed(0)} penalty for ${m.houseno} (${m.month} ${m.year})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Waive Fee'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await ApiService.waiveMaintenancePenalty(m.id!);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Waived late fee for ${m.houseno}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: g.danger,
        ),
      );
    }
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

  Future<void> _deleteExpense(SocietyExpense exp) async {
    if (exp.id == null) return;
    final g = context.griha;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Expense'),
        content: Text(
          'Remove "${exp.title}" (₹${exp.amount.toStringAsFixed(0)})?',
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
      await ApiService.deleteExpense(exp.id!);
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
    final pendingList =
        _records.where((m) => m.status == 'Pending').toList();
    final verifyingList =
        _records.where((m) => m.status == 'Verifying').toList();
    final paidList = _records.where((m) => m.status == 'Paid').toList();
    final collectedAmt = paidList.fold<double>(0, (s, m) => s + m.amount);
    final pendingAmt = _records
        .where((m) => m.status != 'Paid')
        .fold<double>(0, (s, m) => s + m.amount);
    final ratio = _records.isEmpty ? 1.0 : paidList.length / _records.length;

    return Scaffold(
      backgroundColor: g.background,
      body: Column(
        children: [
          // Top segment toggle + settings / export actions
          Container(
            color: g.surface,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        label: Text('Dues Ledger', style: TextStyle(fontSize: 12)),
                        icon: Icon(Icons.receipt_long_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Expenses', style: TextStyle(fontSize: 12)),
                        icon: Icon(Icons.analytics_rounded, size: 16),
                      ),
                    ],
                    selected: {_section},
                    onSelectionChanged: (s) =>
                        setState(() => _section = s.first),
                  ),
                ),
                if (_canManageFinance) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Apply Overdue Late Penalties',
                    icon: Icon(Icons.gavel_rounded, color: g.warningFg),
                    onPressed: _applyLatePenalties,
                  ),
                  IconButton(
                    tooltip: 'Export CSV Ledger',
                    icon: Icon(Icons.download_rounded, color: g.primary),
                    onPressed: _exportCsv,
                  ),
                  IconButton(
                    tooltip: 'Society Payment & Penalty Settings',
                    icon: Icon(Icons.tune_rounded, color: g.primary),
                    onPressed: _openSettingsSheet,
                  ),
                ],
              ],
            ),
          ),
          if (!_canManageFinance)
            Container(
              width: double.infinity,
              color: g.warningBg,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined,
                      size: 16, color: g.warningFg),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'View Only · Billing, penalties & expenses managed by Treasurer & Chairman',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: g.warningFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (_section == 0) ...[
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
                            'Unpaid: ₹${pendingAmt.toStringAsFixed(0)}',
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
                            runSpacing: 4,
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
                              if (verifyingList.isNotEmpty)
                                _SummaryPill(
                                  label: 'Verify',
                                  count: verifyingList.length,
                                  color: g.warningFg,
                                  bg: g.warningBg,
                                  onTap: () => setState(() {
                                    _statusFilter = 'Verifying';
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
              filters: const ['All', 'Pending', 'Verifying', 'Paid'],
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
                                  padding:
                                      const EdgeInsets.fromLTRB(0, 8, 0, 112),
                                  itemCount: _filtered.length,
                                  itemBuilder: (_, i) {
                                    final m = _filtered[i];
                                    return Entrance3D(
                                      index: i,
                                      child: _CommitteeFeeCard(
                                        m: m,
                                        readOnly: !_canManageFinance,
                                        onMarkPaid: () => _markPaid(m),
                                        onReject: () => _rejectVerifying(m),
                                        onWaivePenalty: () => _waivePenalty(m),
                                        onDelete: () => _deleteRecord(m),
                                      ),
                                    );
                                  },
                                ),
                    ),
            ),
          ] else ...[
            Expanded(
              child: _loading
                  ? const GrihaShimmerList(itemCount: 4, cardHeight: 96)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _error != null
                          ? GrihaErrorState(message: _error!, onRetry: _load)
                          : _buildExpensesTab(),
                    ),
            ),
          ],
        ],
      ),
      floatingActionButton: _canManageFinance
          ? FloatingActionButton.extended(
              onPressed: _section == 0 ? _showAddSheet : _showAddExpenseSheet,
              icon: const Icon(Icons.add_rounded),
              label: Text(_section == 0 ? 'Add Record' : 'Add Expense'),
            )
          : null,
    );
  }

  Widget _buildExpensesTab() {
    final g = context.griha;
    final sum = _summary ??
        const FinanceSummary(
          totalBilled: 0,
          totalCollected: 0,
          totalPending: 0,
          verifyingCount: 0,
          totalExpenses: 0,
          netBalance: 0,
          expensesByCategory: [],
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 112),
      children: [
        Tilt3DCard(
          maxTilt: 0.10,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: g.committeeCardColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: g.primary.withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NET SOCIETY BALANCE',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '₹ ${sum.netBalance.toStringAsFixed(0)}',
                  style: AppTheme.tabular(
                    AppTheme.display(context, size: 30, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _FinanceStatChip(
                        label: 'Collected',
                        amount: sum.totalCollected,
                        color: const Color(0xFF4ADE80),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FinanceStatChip(
                        label: 'Expenses',
                        amount: sum.totalExpenses,
                        color: const Color(0xFFFBBF24),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (sum.expensesByCategory.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Spend by Category', style: AppTheme.display(context, size: 15)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: sum.expensesByCategory
                .map(
                  (c) => GrihaStatusBadge(
                    label: '${c.category}: ₹${c.total.toStringAsFixed(0)}',
                    color: g.primary,
                    background: g.primary.withValues(alpha: 0.1),
                  ),
                )
                .toList(),
          ),
        ],
        const SizedBox(height: 18),
        Text('Recorded Expenses', style: AppTheme.display(context, size: 16)),
        const SizedBox(height: 10),
        if (_expenses.isEmpty)
          const SizedBox(
            height: 220,
            child: GrihaEmptyState(
              icon: Icons.receipt_outlined,
              title: 'No expenses recorded yet',
              subtitle: 'Tap Add Expense below to log society expenditures.',
            ),
          )
        else
          ...List.generate(_expenses.length, (i) {
            final exp = _expenses[i];
            return Entrance3D(
              index: i,
              child: Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: g.warningBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.payments_rounded,
                            color: g.warningFg, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              exp.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: g.textPrimary,
                              ),
                            ),
                            Text(
                              '${exp.category} · ${exp.date}${exp.paidTo.isNotEmpty ? ' · ${exp.paidTo}' : ''}',
                              style: TextStyle(
                                  fontSize: 11.5, color: g.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '-₹${exp.amount.toStringAsFixed(0)}',
                        style: AppTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            color: g.danger,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (_canManageFinance)
                        IconButton(
                          tooltip: 'Delete expense',
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 18, color: g.danger),
                          onPressed: () => _deleteExpense(exp),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _FinanceStatChip extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;

  const _FinanceStatChip({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          Text(
            '₹ ${amount.toStringAsFixed(0)}',
            style: AppTheme.tabular(
              TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommitteeFeeCard extends StatelessWidget {
  final Maintenance m;
  final bool readOnly;
  final VoidCallback onMarkPaid;
  final VoidCallback onReject;
  final VoidCallback onWaivePenalty;
  final VoidCallback onDelete;

  const _CommitteeFeeCard({
    required this.m,
    this.readOnly = false,
    required this.onMarkPaid,
    required this.onReject,
    required this.onWaivePenalty,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final isPaid = m.status == 'Paid';
    final isVerifying = m.status == 'Verifying';

    final statusColor = isPaid
        ? g.success
        : isVerifying
            ? g.warningFg
            : g.danger;
    final statusBg = isPaid
        ? g.successBg
        : isVerifying
            ? g.warningBg
            : g.dangerBg;

    final front = Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isPaid
                    ? Icons.verified_rounded
                    : isVerifying
                        ? Icons.hourglass_top_rounded
                        : Icons.pending_rounded,
                color: statusColor,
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
                  if (m.hasPenalty)
                    Text(
                      'Base ₹${m.baseAmount.toStringAsFixed(0)} + Penalty ₹${m.penaltyAmount.toStringAsFixed(0)}',
                      style: AppTheme.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: g.danger,
                        ),
                      ),
                    ),
                  if (m.dueDate != null && m.dueDate!.isNotEmpty && !isPaid)
                    Text(
                      'Due: ${m.dueDate}',
                      style: AppTheme.tabular(
                        TextStyle(fontSize: 11, color: g.textSecondary),
                      ),
                    ),
                  if (isVerifying && m.transactionId != null)
                    Text(
                      'UTR: ${m.transactionId}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: g.warningFg,
                      ),
                    )
                  else if (isPaid && m.paidDate != null)
                    Text(
                      'Paid on ${m.paidDate} · Tap to flip',
                      style: TextStyle(fontSize: 11, color: g.success),
                    ),
                ],
              ),
            ),
            if (!readOnly && isVerifying) ...[
              IconButton(
                tooltip: 'Reject proof',
                icon: Icon(Icons.close_rounded, size: 19, color: g.danger),
                visualDensity: VisualDensity.compact,
                onPressed: onReject,
              ),
              ElevatedButton(
                onPressed: onMarkPaid,
                style: ElevatedButton.styleFrom(
                  backgroundColor: g.success,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: const Text('Verify', style: TextStyle(fontSize: 11.5)),
              ),
            ] else if (!readOnly && !isPaid) ...[
              if (m.hasPenalty)
                IconButton(
                  tooltip: 'Waive late fee',
                  icon: Icon(Icons.money_off_rounded,
                      size: 19, color: g.warningFg),
                  visualDensity: VisualDensity.compact,
                  onPressed: onWaivePenalty,
                ),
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
                label: isPaid
                    ? 'PAID'
                    : isVerifying
                        ? 'VERIFYING'
                        : 'PENDING',
                color: statusColor,
                background: statusBg,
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
  final double defaultFee;
  final VoidCallback onAdded;

  const _AddMaintenanceSheet({
    required this.months,
    required this.defaultFee,
    required this.onAdded,
  });

  @override
  State<_AddMaintenanceSheet> createState() => _AddMaintenanceSheetState();
}

class _AddMaintenanceSheetState extends State<_AddMaintenanceSheet> {
  final _houseCtrl = TextEditingController();
  late final TextEditingController _amountCtrl;
  late String _month;
  late String _year;
  bool _saving = false;
  bool _batchAll = false;
  List<MemberWithFamily> _members = [];

  @override
  void initState() {
    super.initState();
    _amountCtrl =
        TextEditingController(text: widget.defaultFee.toStringAsFixed(0));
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

class _SocietySettingsSheet extends StatefulWidget {
  final SocietySettings initial;
  final VoidCallback onSaved;

  const _SocietySettingsSheet({
    required this.initial,
    required this.onSaved,
  });

  @override
  State<_SocietySettingsSheet> createState() => _SocietySettingsSheetState();
}

class _SocietySettingsSheetState extends State<_SocietySettingsSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _upiCtrl;
  late final TextEditingController _bankCtrl;
  late final TextEditingController _acctCtrl;
  late final TextEditingController _ifscCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _dueDayCtrl;
  late final TextEditingController _graceDaysCtrl;
  late final TextEditingController _lateValCtrl;
  late String _lateFeeType;
  late bool _autoPenalty;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial.societyName);
    _upiCtrl = TextEditingController(text: widget.initial.upiId);
    _bankCtrl = TextEditingController(text: widget.initial.bankName);
    _acctCtrl = TextEditingController(text: widget.initial.accountNumber);
    _ifscCtrl = TextEditingController(text: widget.initial.ifscCode);
    _feeCtrl = TextEditingController(
      text: widget.initial.defaultMonthlyFee.toStringAsFixed(0),
    );
    _dueDayCtrl = TextEditingController(text: '${widget.initial.dueDay}');
    _graceDaysCtrl =
        TextEditingController(text: '${widget.initial.graceDays}');
    _lateValCtrl = TextEditingController(
      text: widget.initial.lateFeeValue.toStringAsFixed(0),
    );
    _lateFeeType = widget.initial.lateFeeType;
    _autoPenalty = widget.initial.autoPenaltyEnabled;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _upiCtrl.dispose();
    _bankCtrl.dispose();
    _acctCtrl.dispose();
    _ifscCtrl.dispose();
    _feeCtrl.dispose();
    _dueDayCtrl.dispose();
    _graceDaysCtrl.dispose();
    _lateValCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final fee = double.tryParse(_feeCtrl.text.trim());
    final dueDay = int.tryParse(_dueDayCtrl.text.trim());
    final graceDays = int.tryParse(_graceDaysCtrl.text.trim());
    final lateVal = double.tryParse(_lateValCtrl.text.trim());
    if (_nameCtrl.text.trim().isEmpty ||
        _upiCtrl.text.trim().isEmpty ||
        fee == null ||
        fee <= 0 ||
        dueDay == null ||
        dueDay < 1 ||
        dueDay > 28 ||
        graceDays == null ||
        graceDays < 0 ||
        lateVal == null ||
        lateVal < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Check society name, UPI, fee, due day (1–28), and penalty values',
          ),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.updateSettings({
        'society_name': _nameCtrl.text.trim(),
        'upi_id': _upiCtrl.text.trim(),
        'bank_name': _bankCtrl.text.trim(),
        'account_number': _acctCtrl.text.trim(),
        'ifsc_code': _ifscCtrl.text.trim().toUpperCase(),
        'default_monthly_fee': fee,
        'due_day': dueDay,
        'grace_days': graceDays,
        'late_fee_type': _lateFeeType,
        'late_fee_value': lateVal,
        'auto_penalty_enabled': _autoPenalty,
      });
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
      show3DSuccessDialog(
        context,
        title: 'Settings Saved',
        subtitle: 'Updated society UPI and billing configuration.',
      );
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
        MediaQuery.of(context).viewInsets.bottom + 24,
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
            Text('Society Payment Settings',
                style: AppTheme.display(context, size: 19)),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Society Name',
                prefixIcon: Icon(Icons.apartment_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _upiCtrl,
              decoration: InputDecoration(
                labelText: 'Society UPI ID',
                prefixIcon: Icon(Icons.qr_code_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _feeCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Default Monthly Maintenance (₹)',
                prefixIcon:
                    Icon(Icons.currency_rupee_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bankCtrl,
              decoration: InputDecoration(
                labelText: 'Bank Name (optional)',
                prefixIcon:
                    Icon(Icons.account_balance_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _acctCtrl,
                    decoration: const InputDecoration(labelText: 'Account No'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ifscCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'IFSC Code'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Late-Payment Billing Rules',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: g.textPrimary,
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _autoPenalty,
              onChanged: (v) => setState(() => _autoPenalty = v),
              title: const Text(
                'Auto-apply overdue late penalties',
                style: TextStyle(fontSize: 13.5),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dueDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Due Day (1–28)',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _graceDaysCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Grace Days',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('Flat ₹'),
                  selected: _lateFeeType == 'flat',
                  onSelected: (_) => setState(() => _lateFeeType = 'flat'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Percent %'),
                  selected: _lateFeeType == 'percent',
                  onSelected: (_) => setState(() => _lateFeeType = 'percent'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _lateValCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _lateFeeType == 'percent'
                          ? 'Penalty (%)'
                          : 'Penalty (₹)',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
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
                    : const Text('Save Settings'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddExpenseSheet extends StatefulWidget {
  final VoidCallback onAdded;
  const _AddExpenseSheet({required this.onAdded});

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _paidToCtrl = TextEditingController();
  String _category = 'Security';
  bool _saving = false;

  static const _categories = [
    'Security',
    'Utilities',
    'Repairs',
    'Cleaning',
    'AMC',
    'Events',
    'Other',
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _paidToCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (_titleCtrl.text.trim().isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Title and positive amount are required')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.addExpense({
        'title': _titleCtrl.text.trim(),
        'category': _category,
        'amount': amount,
        'paid_to': _paidToCtrl.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context);
      widget.onAdded();
      show3DSuccessDialog(
        context,
        title: 'Expense Logged',
        subtitle:
            'Recorded ₹${amount.toStringAsFixed(0)} under $_category.',
      );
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
        MediaQuery.of(context).viewInsets.bottom + 24,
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
            Text('Log Society Expense',
                style: AppTheme.display(context, size: 19)),
            const SizedBox(height: 16),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: 'Expense Title',
                hintText: 'e.g. Watchman monthly salary',
                prefixIcon: Icon(Icons.description_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      isDense: true,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _category,
                        isDense: true,
                        items: _categories
                            .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c,
                                      style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _category = v!),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Amount (₹)',
                      prefixIcon:
                          Icon(Icons.currency_rupee_rounded, color: g.primary),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _paidToCtrl,
              decoration: InputDecoration(
                labelText: 'Paid To / Vendor (optional)',
                prefixIcon: Icon(Icons.storefront_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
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
                    : const Text('Save Expense'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
