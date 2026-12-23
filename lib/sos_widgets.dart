/*
 * sos_widgets.dart
 *
 * Feature 2: In-App Panic / Emergency SOS Alert Broadcast.
 * Provides:
 * - SosLiveBanner: persistent top alert strip on Guard, Committee & Resident
 *   homes whenever an Active or Acknowledged SOS exists in the society.
 * - showSosTriggerSheet: 1-tap emergency category picker & SOS broadcaster.
 * - showSosConsoleSheet: live incident log with Guard/Committee Acknowledge &
 *   Resolve actions (plus household false-alarm cancellation).
 * - SosContactsBannerCard: emergency trigger & incident console strip embedded
 *   at the top of the Gate -> SOS contacts view.
 */

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

const List<({String label, IconData icon})> _kSosCategories = [
  (label: 'Security', icon: Icons.shield_rounded),
  (label: 'Medical', icon: Icons.medical_services_rounded),
  (label: 'Fire', icon: Icons.local_fire_department_rounded),
  (label: 'Lift Stuck', icon: Icons.elevator_rounded),
];

class SosLiveBanner extends StatefulWidget {
  final MemberCredential member;
  const SosLiveBanner({super.key, required this.member});

  @override
  State<SosLiveBanner> createState() => SosLiveBannerState();
}

class SosLiveBannerState extends State<SosLiveBanner> {
  List<SosAlert> _openAlerts = const [];
  Timer? _pollTimer;
  int? _busyId;

  @override
  void initState() {
    super.initState();
    load();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => load(silent: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> load({bool silent = true}) async {
    try {
      final all = await ApiService.getSosAlerts();
      if (!mounted) return;
      setState(() {
        _openAlerts = all.where((a) => a.isOpen).toList();
      });
    } catch (_) {
      // Keep UI quiet if offline or background poll fails.
    }
  }

  Future<void> _ack(SosAlert alert) async {
    setState(() => _busyId = alert.id);
    try {
      await ApiService.acknowledgeSos(alert.id);
      if (!mounted) return;
      await load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _resolve(SosAlert alert) async {
    setState(() => _busyId = alert.id);
    try {
      await ApiService.resolveSos(alert.id);
      if (!mounted) return;
      await load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_openAlerts.isEmpty) return const SizedBox.shrink();
    final g = context.griha;
    final top = _openAlerts.first;
    final isPriv = widget.member.isGuard || widget.member.isCommittee;
    final isOwner =
        top.houseno.toUpperCase() == widget.member.houseno.toUpperCase();
    final busy = _busyId == top.id;
    final extra = _openAlerts.length - 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: g.dangerBg,
        border: Border(
          bottom: BorderSide(color: g.danger.withValues(alpha: 0.45), width: 1.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: g.danger,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.sos_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => showSosConsoleSheet(
                context,
                member: widget.member,
                onUpdated: load,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${top.category.toUpperCase()} SOS · Unit ${top.houseno}',
                          style: TextStyle(
                            color: g.danger,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (extra > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: g.danger,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '+$extra more',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    top.isAcknowledged
                        ? 'Ack by ${top.acknowledgedBy ?? "Security"}${top.note.isNotEmpty ? " · ${top.note}" : ""}'
                        : '${top.familyname} · ${top.note.isNotEmpty ? top.note : "Immediate assistance requested"}',
                    style: TextStyle(
                      color: g.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
          if (isPriv && top.isActive)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: g.warningFg,
              ),
              onPressed: busy ? null : () => _ack(top),
              child: const Text('Ack'),
            ),
          if (isPriv || isOwner)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: g.danger,
              ),
              onPressed: busy ? null : () => _resolve(top),
              child: const Text('Resolve'),
            )
          else
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: g.danger,
              ),
              onPressed: () => showSosConsoleSheet(
                context,
                member: widget.member,
                onUpdated: load,
              ),
              child: const Text('View'),
            ),
        ],
      ),
    );
  }
}

Future<void> showSosTriggerSheet(
  BuildContext context, {
  required MemberCredential member,
  VoidCallback? onTriggered,
}) async {
  final g = context.griha;
  final noteCtrl = TextEditingController();
  String category = 'Security';
  bool sending = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Container(
        decoration: BoxDecoration(
          color: g.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: g.danger.withValues(alpha: 0.45)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: g.dangerBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.sos_rounded, color: g.danger, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Emergency SOS Broadcast',
                          style: AppTheme.display(ctx, size: 18),
                        ),
                        Text(
                          'Unit ${member.houseno} · Alerts Gate Security & Committee',
                          style: TextStyle(
                            fontSize: 12,
                            color: g.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Select Emergency Type',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: g.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.9,
                children: _kSosCategories.map((c) {
                  final selected = category == c.label;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setModalState(() => category = c.label),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: selected ? g.dangerBg : g.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? g.danger : g.surfaceBorder,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            c.icon,
                            size: 18,
                            color: selected ? g.danger : g.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: selected ? g.danger : g.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Location / Urgent Note (optional)',
                  hintText: 'e.g. Basement lift 2 stuck / Elderly fall',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: g.danger,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: sending
                      ? null
                      : () async {
                          HapticFeedback.heavyImpact();
                          setModalState(() => sending = true);
                          try {
                            await ApiService.triggerSos(
                              category: category,
                              note: noteCtrl.text,
                            );
                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            onTriggered?.call();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: g.danger,
                                content: Text(
                                  '$category SOS broadcast sent to Gate & Committee!',
                                ),
                              ),
                            );
                          } catch (e) {
                            setModalState(() => sending = false);
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text(ApiService.friendlyError(e)),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.campaign_rounded),
                  label: sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('BROADCAST SOS ALERT NOW'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(noteCtrl.dispose);
}

Future<void> showSosConsoleSheet(
  BuildContext context, {
  required MemberCredential member,
  VoidCallback? onUpdated,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SosConsoleSheetBody(
      member: member,
      onUpdated: onUpdated,
    ),
  );
}

class _SosConsoleSheetBody extends StatefulWidget {
  final MemberCredential member;
  final VoidCallback? onUpdated;
  const _SosConsoleSheetBody({required this.member, this.onUpdated});

  @override
  State<_SosConsoleSheetBody> createState() => _SosConsoleSheetBodyState();
}

class _SosConsoleSheetBodyState extends State<_SosConsoleSheetBody> {
  List<SosAlert> _alerts = [];
  bool _loading = true;
  String? _error;
  int? _busyId;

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
      final list = await ApiService.getSosAlerts();
      if (!mounted) return;
      setState(() {
        _alerts = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiService.friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _act(int id, {required bool ack}) async {
    setState(() => _busyId = id);
    try {
      if (ack) {
        await ApiService.acknowledgeSos(id);
      } else {
        await ApiService.resolveSos(id);
      }
      widget.onUpdated?.call();
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ApiService.friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final isPriv = widget.member.isGuard || widget.member.isCommittee;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.78,
      ),
      decoration: BoxDecoration(
        color: g.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: g.surfaceBorder),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.crisis_alert_rounded, color: g.danger, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'SOS Emergency Console',
                  style: AppTheme.display(context, size: 18),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                icon: Icon(Icons.refresh_rounded, color: g.textSecondary),
                onPressed: _load,
              ),
              if (!widget.member.isGuard)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: g.danger,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    showSosTriggerSheet(
                      context,
                      member: widget.member,
                      onTriggered: widget.onUpdated,
                    );
                  },
                  icon: const Icon(Icons.sos_rounded, size: 16),
                  label: const Text('Raise'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const GrihaShimmerList(itemCount: 3, cardHeight: 84)
                : _error != null
                    ? GrihaErrorState(message: _error!, onRetry: _load)
                    : _alerts.isEmpty
                        ? const GrihaEmptyState(
                            icon: Icons.verified_user_outlined,
                            title: 'No SOS alerts',
                            subtitle:
                                'Emergency panic alerts from residents appear here immediately.',
                          )
                        : ListView.builder(
                            itemCount: _alerts.length,
                            itemBuilder: (_, i) {
                              final a = _alerts[i];
                              final isOwner = a.houseno.toUpperCase() ==
                                  widget.member.houseno.toUpperCase();
                              final color = a.isActive
                                  ? g.danger
                                  : a.isAcknowledged
                                      ? g.warningFg
                                      : g.success;
                              final bg = a.isActive
                                  ? g.dangerBg
                                  : a.isAcknowledged
                                      ? g.warningBg
                                      : g.successBg;
                              final busy = _busyId == a.id;

                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${a.category} · Unit ${a.houseno} (${a.familyname})',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                                color: g.textPrimary,
                                              ),
                                            ),
                                          ),
                                          GrihaStatusBadge(
                                            label: a.status,
                                            color: color,
                                            background: bg,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      if (a.note.isNotEmpty)
                                        Text(
                                          a.note,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: g.textPrimary,
                                          ),
                                        ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Raised: ${a.createdAt}'
                                        '${a.acknowledgedBy != null ? ' · Ack: ${a.acknowledgedBy}' : ''}'
                                        '${a.resolvedBy != null ? ' · Resolved: ${a.resolvedBy}' : ''}',
                                        style: AppTheme.tabular(
                                          TextStyle(
                                            fontSize: 11,
                                            color: g.textSecondary,
                                          ),
                                        ),
                                      ),
                                      if (a.isOpen && (isPriv || isOwner)) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            if (isPriv && a.isActive)
                                              OutlinedButton(
                                                style: OutlinedButton.styleFrom(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  foregroundColor: g.warningFg,
                                                ),
                                                onPressed: busy
                                                    ? null
                                                    : () =>
                                                        _act(a.id, ack: true),
                                                child: const Text('Acknowledge'),
                                              ),
                                            if (isPriv && a.isActive)
                                              const SizedBox(width: 8),
                                            FilledButton(
                                              style: FilledButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                backgroundColor: g.success,
                                              ),
                                              onPressed: busy
                                                  ? null
                                                  : () =>
                                                      _act(a.id, ack: false),
                                              child: const Text('Mark Resolved'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class SosContactsBannerCard extends StatelessWidget {
  final MemberCredential member;
  const SosContactsBannerCard({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: g.dangerBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: g.danger.withValues(alpha: 0.38)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: g.danger,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.sos_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Panic SOS Broadcast',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: g.danger,
                    ),
                  ),
                  Text(
                    'Alert security gate & committee immediately',
                    style: TextStyle(fontSize: 11.5, color: g.textPrimary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!member.isGuard)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: g.danger,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () =>
                        showSosTriggerSheet(context, member: member),
                    child: const Text('SOS'),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: g.textPrimary,
                  ),
                  onPressed: () =>
                      showSosConsoleSheet(context, member: member),
                  child: const Text('Incidents'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
