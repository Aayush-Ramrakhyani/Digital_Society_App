/*
 * member_dues_tab.dart
 *
 * Dedicated Maintenance & Dues hub for residents. Displays a 3D radial
 * payment completion gauge, total pending balance, 1-tap UPI payment with
 * bank-details fallback sheet, and 3D flippable digital receipts for paid
 * months revealing transactionId and paidDate on the back.
 */

import 'package:flutter/material.dart';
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
  bool _loading = true;
  String? _error;
  String _filter = 'All';

  static const _filters = ['All', 'Pending', 'Paid'];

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
      final data =
          await ApiService.getMemberMaintenance(widget.member.houseno);
      if (mounted) {
        setState(() {
          _records = data;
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
    const upiId = 'societyupi@okaxis';
    final amount = m.amount.toStringAsFixed(0);
    final note = Uri.encodeComponent(
        'Griha ${widget.member.houseno} ${m.month} ${m.year}');
    final uri = Uri.parse(
        'upi://pay?pa=$upiId&pn=Griha+Society&am=$amount&cu=INR&tn=$note');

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
              'Society Payment Details',
              style: AppTheme.display(context, size: 19),
            ),
            const SizedBox(height: 16),
            _SheetInfoRow(
              label: 'Amount Due',
              value: '₹ ${m.amount.toStringAsFixed(0)}',
            ),
            _SheetInfoRow(label: 'Period', value: '${m.month} ${m.year}'),
            _SheetInfoRow(label: 'House No', value: widget.member.houseno),
            const _SheetInfoRow(label: 'UPI ID', value: 'societyupi@okaxis'),
            const _SheetInfoRow(
              label: 'Account Name',
              value: 'Griha Society',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: g.warningBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: g.warning.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_rounded, color: g.warningFg, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'After paying, share your transaction ID with the society secretary.',
                      style: TextStyle(
                        fontSize: 12,
                        color: g.warningFg,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final pendingList =
        _records.where((m) => m.status != 'Paid').toList();
    final paidList = _records.where((m) => m.status == 'Paid').toList();
    final totalPendingAmt =
        pendingList.fold<double>(0, (sum, m) => sum + m.amount);
    final totalAmt = _records.fold<double>(0, (sum, m) => sum + m.amount);
    final paidRatio = _records.isEmpty
        ? 1.0
        : (paidList.length / _records.length);

    final visible = _records.where((m) {
      if (_filter == 'Pending') return m.status != 'Paid';
      if (_filter == 'Paid') return m.status == 'Paid';
      return true;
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
                // Dues summary hero card with 3D gauge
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
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '₹ ${totalPendingAmt.toStringAsFixed(0)}',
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
                                pendingList.isEmpty
                                    ? 'All maintenance dues are settled!'
                                    : '${pendingList.length} pending bill${pendingList.length == 1 ? '' : 's'} · Total ₹${totalAmt.toStringAsFixed(0)}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 12,
                                ),
                              ),
                              if (pendingList.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                ElevatedButton.icon(
                                  onPressed: () => _payUPI(pendingList.first),
                                  icon: const Icon(Icons.bolt_rounded, size: 16),
                                  label: Text(
                                    'Pay ${pendingList.first.month}',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: g.accent,
                                    foregroundColor: const Color(0xFF18083B),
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
                            trackColor: Colors.white.withValues(alpha: 0.2),
                            size: 88,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Filter chips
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
                          fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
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
                        onPayUpi: () => _payUPI(visible[i]),
                        onShowBank: () => _showPaymentDetails(visible[i]),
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
  final VoidCallback onPayUpi;
  final VoidCallback onShowBank;

  const _DuesCard({
    required this.m,
    required this.houseno,
    required this.onPayUpi,
    required this.onShowBank,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final isPaid = m.status == 'Paid';

    final front = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPaid
              ? g.success.withValues(alpha: 0.35)
              : g.danger.withValues(alpha: 0.35),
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
                  color: isPaid ? g.successBg : g.dangerBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isPaid ? Icons.verified_rounded : Icons.schedule_rounded,
                  color: isPaid ? g.success : g.danger,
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
                          color: isPaid ? g.success : g.danger,
                        ),
                      ),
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
                  label: 'DUE',
                  color: g.danger,
                  background: g.dangerBg,
                ),
            ],
          ),
          if (!isPaid) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onShowBank,
                    icon: const Icon(Icons.account_balance_rounded, size: 15),
                    label: const Text('Bank Info', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onPayUpi,
                    icon: const Icon(Icons.payment_rounded, size: 15),
                    label: const Text('Pay UPI', style: TextStyle(fontSize: 12)),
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

    // Paid cards flip 180° in 3D to reveal the Digital Maintenance Receipt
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
              Icon(Icons.flip_to_front_rounded,
                  size: 16, color: g.textSecondary),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: g.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ReceiptKV(label: 'House', value: houseno),
              ),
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
