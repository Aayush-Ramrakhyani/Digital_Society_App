/*
 * member_dues_tab.dart
 *
 * Dedicated Maintenance & Dues hub for residents. Fetches live SocietySettings
 * for dynamic UPI/bank details, lets residents launch UPI or submit UTR payment
 * proof for committee verification ('Verifying' status), and renders 3D
 * flippable digital receipts with one-tap clipboard export.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class MemberDuesTab extends StatefulWidget {
  final MemberCredential member;
  const MemberDuesTab({super.key, required this.member});

  @override
  State<MemberDuesTab> createState() => _MemberDuesTabState();
}

class _MemberDuesTabState extends State<MemberDuesTab> {
  List<Maintenance> _records = [];
  SocietySettings _settings = const SocietySettings();
  bool _loading = true;
  String? _error;
  String _filter = 'All';

  static const _filters = ['All', 'Pending', 'Verifying', 'Paid'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getMemberMaintenance(widget.member.houseno),
        ApiService.getSettings().catchError((_) => const SocietySettings()),
      ]);
      if (mounted) {
        setState(() {
          _records = results[0] as List<Maintenance>;
          _settings = results[1] as SocietySettings;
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

  Future<void> _payUPI(Maintenance m) async {
    final upiId = _settings.upiId;
    final name = Uri.encodeComponent(_settings.societyName);
    final amount = m.amount.toStringAsFixed(0);
    final note = Uri.encodeComponent(
        '${widget.member.houseno} ${m.month} ${m.year}');
    final uri = Uri.parse(
        'upi://pay?pa=$upiId&pn=$name&am=$amount&cu=INR&tn=$note');

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (!mounted) return;
      _showPaymentDetails(m);
    }
  }

  void _showPaymentDetails(Maintenance m) {
    final g = context.griha;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.surfaceBorder),
        ),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: g.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: g.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_balance_rounded,
                  color: g.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${_settings.societyName} Payment Info',
                style: AppTheme.display(context, size: 19),
              ),
              const SizedBox(height: 16),
              _SheetInfoRow(
                label: 'Amount Due',
                value: '₹ ${m.amount.toStringAsFixed(0)}',
              ),
              _SheetInfoRow(label: 'Period', value: '${m.month} ${m.year}'),
              _SheetInfoRow(label: 'House No', value: widget.member.houseno),
              _SheetInfoRow(label: 'UPI ID', value: _settings.upiId),
              if (_settings.bankName.isNotEmpty)
                _SheetInfoRow(label: 'Bank', value: _settings.bankName),
              if (_settings.accountNumber.isNotEmpty)
                _SheetInfoRow(
                    label: 'Account No', value: _settings.accountNumber),
              if (_settings.ifscCode.isNotEmpty)
                _SheetInfoRow(label: 'IFSC', value: _settings.ifscCode),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _settings.upiId));
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('UPI ID copied!')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy UPI'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _openSubmitUtrSheet(m);
                      },
                      icon: const Icon(Icons.receipt_rounded, size: 16),
                      label: const Text('Submit UTR'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSubmitUtrSheet(Maintenance m) {
    final g = context.griha;
    final utrCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    bool saving = false;
    String? err;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: g.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: g.surfaceBorder),
          ),
          padding: EdgeInsets.fromLTRB(
            22,
            14,
            22,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                  'Submit Payment Proof',
                  style: AppTheme.display(ctx, size: 19),
                ),
                Text(
                  '${m.month} ${m.year} · ₹${m.amount.toStringAsFixed(0)}',
                  style: TextStyle(fontSize: 13, color: g.textSecondary),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: utrCtrl,
                  decoration: InputDecoration(
                    labelText: 'UTR / Transaction Reference',
                    hintText: 'e.g. 429810482192',
                    errorText: err,
                    prefixIcon: Icon(Icons.tag_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: 'Payment App / Note (optional)',
                    hintText: 'e.g. Paid via GPay',
                    prefixIcon: Icon(Icons.notes_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final utr = utrCtrl.text.trim();
                            if (utr.length < 3) {
                              setModalState(() =>
                                  err = 'Enter a valid UTR / reference (3+ chars)');
                              return;
                            }
                            setModalState(() {
                              saving = true;
                              err = null;
                            });
                            try {
                              await ApiService.submitMaintenancePayment(
                                m.id!,
                                utr,
                                note: noteCtrl.text.trim(),
                              );
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                              if (mounted) {
                                show3DSuccessDialog(
                                  context,
                                  title: 'Proof Submitted',
                                  subtitle:
                                      'Sent UTR "$utr" to the committee for verification.',
                                );
                              }
                            } catch (e) {
                              setModalState(() {
                                saving = false;
                                err = ApiService.friendlyError(e);
                              });
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Submit for Verification'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      utrCtrl.dispose();
      noteCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final pendingList =
        _records.where((m) => m.status == 'Pending').toList();
    final verifyingList =
        _records.where((m) => m.status == 'Verifying').toList();
    final paidList = _records.where((m) => m.status == 'Paid').toList();
    final totalUnpaidAmt = _records
        .where((m) => m.status != 'Paid')
        .fold<double>(0, (sum, m) => sum + m.amount);
    final totalAmt = _records.fold<double>(0, (sum, m) => sum + m.amount);
    final paidRatio = _records.isEmpty ? 1.0 : (paidList.length / _records.length);

    final visible = _records.where((m) {
      if (_filter == 'All') return true;
      return m.status == _filter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: _loading
          ? const GrihaShimmerList(itemCount: 4, cardHeight: 118)
          : _error != null
              ? GrihaErrorState(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
                  children: [
                    Tilt3DCard(
                      maxTilt: 0.10,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: g.memberCardColors,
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
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'OUTSTANDING DUES',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.75),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '₹ ${totalUnpaidAmt.toStringAsFixed(0)}',
                                    style: AppTheme.tabular(
                                      AppTheme.display(
                                        context,
                                        size: 30,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    pendingList.isEmpty && verifyingList.isEmpty
                                        ? 'All maintenance dues are settled!'
                                        : '${pendingList.length} due · ${verifyingList.length} verifying · Total ₹${totalAmt.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_settings.penaltyRuleSummary}${_settings.autoPenaltyEnabled ? ' · Auto' : ''}',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.72),
                                      fontSize: 11,
                                    ),
                                  ),
                                  if (pendingList.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          _payUPI(pendingList.first),
                                      icon: const Icon(Icons.bolt_rounded,
                                          size: 16),
                                      label: Text(
                                        'Pay ${pendingList.first.month}',
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: g.accent,
                                        foregroundColor:
                                            const Color(0xFF1C1917),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 9),
                                        minimumSize: Size.zero,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Radial3DGauge(
                                progress: paidRatio,
                                centerValue: '${(paidRatio * 100).round()}%',
                                centerLabel: 'Cleared',
                                color: g.accent,
                                trackColor:
                                    Colors.white.withValues(alpha: 0.2),
                                size: 88,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filters.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final f = _filters[i];
                          final count = f == 'All'
                              ? _records.length
                              : f == 'Pending'
                                  ? pendingList.length
                                  : f == 'Verifying'
                                      ? verifyingList.length
                                      : paidList.length;
                          final sel = _filter == f;
                          return FilterChip(
                            label: Text('$f ($count)'),
                            selected: sel,
                            onSelected: (_) => setState(() => _filter = f),
                            selectedColor: g.primary.withValues(alpha: 0.16),
                            checkmarkColor: g.primary,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: sel ? g.primary : g.textSecondary,
                              fontWeight:
                                  sel ? FontWeight.w600 : FontWeight.w500,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (visible.isEmpty)
                      SizedBox(
                        height: 280,
                        child: GrihaEmptyState(
                          icon: Icons.account_balance_wallet_outlined,
                          title: _records.isEmpty
                              ? 'No maintenance bills yet'
                              : 'No $_filter records',
                          subtitle: _records.isEmpty
                              ? 'Maintenance records added by your committee will appear here.'
                              : 'Switch filters above to see other bills.',
                        ),
                      )
                    else
                      ...List.generate(
                        visible.length,
                        (i) => Entrance3D(
                          index: i,
                          child: _DuesCard(
                            m: visible[i],
                            houseno: widget.member.houseno,
                            societyName: _settings.societyName,
                            onPayUpi: () => _payUPI(visible[i]),
                            onShowBank: () => _showPaymentDetails(visible[i]),
                            onSubmitUtr: () => _openSubmitUtrSheet(visible[i]),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _DuesCard extends StatelessWidget {
  final Maintenance m;
  final String houseno;
  final String societyName;
  final VoidCallback onPayUpi;
  final VoidCallback onShowBank;
  final VoidCallback onSubmitUtr;

  const _DuesCard({
    required this.m,
    required this.houseno,
    required this.societyName,
    required this.onPayUpi,
    required this.onShowBank,
    required this.onSubmitUtr,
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

    final front = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.35),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isPaid
                      ? Icons.verified_rounded
                      : isVerifying
                          ? Icons.hourglass_top_rounded
                          : Icons.schedule_rounded,
                  color: statusColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m.month} ${m.year}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: g.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '₹ ${m.amount.toStringAsFixed(0)}',
                      style: AppTheme.tabular(
                        TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                    if (m.hasPenalty)
                      Text(
                        'Base ₹${m.baseAmount.toStringAsFixed(0)} + Late Fee ₹${m.penaltyAmount.toStringAsFixed(0)}',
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
                        'Due on ${m.dueDate}',
                        style: AppTheme.tabular(
                          TextStyle(
                            fontSize: 11,
                            color: g.textSecondary,
                          ),
                        ),
                      ),
                    if (isVerifying && m.transactionId != null)
                      Text(
                        'UTR: ${m.transactionId}',
                        style: TextStyle(fontSize: 11, color: g.warningFg),
                      ),
                  ],
                ),
              ),
              if (isPaid)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GrihaStatusBadge(
                      label: 'PAID',
                      color: g.success,
                      background: g.successBg,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap for receipt',
                      style: TextStyle(fontSize: 10.5, color: g.primary),
                    ),
                  ],
                )
              else
                GrihaStatusBadge(
                  label: isVerifying ? 'VERIFYING' : 'DUE',
                  color: statusColor,
                  background: statusBg,
                ),
            ],
          ),
          if (!isPaid && !isVerifying) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onShowBank,
                    icon: const Icon(Icons.account_balance_rounded, size: 15),
                    label: const Text('Details', style: TextStyle(fontSize: 11.5)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSubmitUtr,
                    icon: const Icon(Icons.receipt_rounded, size: 15),
                    label: const Text('Submit UTR',
                        style: TextStyle(fontSize: 11.5)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onPayUpi,
                    icon: const Icon(Icons.payment_rounded, size: 15),
                    label: const Text('Pay UPI',
                        style: TextStyle(fontSize: 11.5)),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    if (!isPaid) return front;

    final receiptText =
        'RECEIPT · $societyName\nHouse: $houseno\nPeriod: ${m.month} ${m.year}\nAmount: ₹${m.amount.toStringAsFixed(0)}\nPaid On: ${m.paidDate ?? 'Verified'}\nTxn ID: ${m.transactionId ?? 'Committee Desk'}';

    final receiptBack = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [g.surfaceElevated, g.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: g.success.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: g.cardShadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: g.success, size: 20),
              const SizedBox(width: 8),
              Text(
                'DIGITAL RECEIPT · ${m.month.toUpperCase()}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: g.success,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: receiptText));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Receipt copied to clipboard!')),
                  );
                },
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: const Text('Copy', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: g.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _ReceiptKV(label: 'House', value: houseno)),
              Expanded(
                child: _ReceiptKV(
                  label: 'Amount',
                  value: '₹${m.amount.toStringAsFixed(0)}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ReceiptKV(
                  label: 'Paid On',
                  value: m.paidDate ?? 'Verified',
                ),
              ),
              Expanded(
                child: _ReceiptKV(
                  label: 'Txn ID',
                  value: (m.transactionId != null && m.transactionId!.isNotEmpty)
                      ? m.transactionId!
                      : 'Committee Desk',
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return FlipCard3D(front: front, back: receiptBack);
  }
}

class _ReceiptKV extends StatelessWidget {
  final String label;
  final String value;
  const _ReceiptKV({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 10.5, color: g.textSecondary)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(
            TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: g.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SheetInfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _SheetInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: g.textSecondary, fontSize: 13)),
          const Spacer(),
          Text(
            value,
            style: AppTheme.tabular(
              TextStyle(
                fontWeight: FontWeight.w600,
                color: g.textPrimary,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
