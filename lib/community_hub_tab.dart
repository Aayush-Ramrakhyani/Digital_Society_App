/*
 * community_hub_tab.dart
 *
 * Society Polls & AGM Voting + Amenity Booking workspace.
 * Residents can vote once per household in active polls and reserve shared
 * society amenities (with server-side date/slot conflict checks). Committee
 * members can create/close/delete polls and configure new amenities.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'api_service.dart';
import 'asset_tracker_page.dart';
import 'document_vault_view.dart';
import 'marketplace_view.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class CommunityHubPage extends StatelessWidget {
  final MemberCredential member;
  final int initialSection;
  const CommunityHubPage({
    super.key,
    required this.member,
    this.initialSection = 0,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Community Hub'),
        flexibleSpace: Container(decoration: g.headerDecoration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            tooltip: 'Assets & AMC Compliance',
            icon: const Icon(Icons.build_circle_outlined, color: Colors.white),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AssetTrackerPage(member: member),
              ),
            ),
          ),
          const ThemeToggleButton(),
        ],
      ),
      body: CommunityHubBody(
        member: member,
        initialSection: initialSection,
      ),
    );
  }
}

class CommunityHubBody extends StatefulWidget {
  final MemberCredential member;
  final int initialSection;
  const CommunityHubBody({
    super.key,
    required this.member,
    this.initialSection = 0,
  });

  @override
  State<CommunityHubBody> createState() => _CommunityHubBodyState();
}

class _CommunityHubBodyState extends State<CommunityHubBody> {
  late int _section = widget.initialSection; // 0=Polls, 1=Spaces, 2=Docs, 3=Market
  List<SocietyPoll> _polls = [];
  List<Amenity> _amenities = [];
  List<AmenityBooking> _bookings = [];
  bool _loading = true;
  String? _error;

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
        ApiService.getPolls(),
        ApiService.getAmenities(),
        ApiService.getBookings(),
      ]);
      if (mounted) {
        setState(() {
          _polls = results[0] as List<SocietyPoll>;
          _amenities = results[1] as List<Amenity>;
          _bookings = results[2] as List<AmenityBooking>;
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

  Future<void> _vote(SocietyPoll poll, int optionIdx) async {
    try {
      await ApiService.castVote(poll.id, optionIdx);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Vote recorded for "${poll.options[optionIdx]}"')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ApiService.friendlyError(e)),
            backgroundColor: context.griha.danger,
          ),
        );
      }
    }
  }

  void _openCreatePollSheet() {
    final g = context.griha;
    final questionCtrl = TextEditingController();
    final opt1Ctrl = TextEditingController(text: 'Approve');
    final opt2Ctrl = TextEditingController(text: 'Defer');
    final opt3Ctrl = TextEditingController();
    bool saving = false;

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
                Text('Create Society Poll',
                    style: AppTheme.display(ctx, size: 19)),
                const SizedBox(height: 14),
                TextField(
                  controller: questionCtrl,
                  decoration: InputDecoration(
                    labelText: 'Question / Proposal',
                    prefixIcon: Icon(Icons.how_to_vote_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: opt1Ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Option 1',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: opt2Ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Option 2',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: opt3Ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Option 3 (optional)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final options = [
                              opt1Ctrl.text.trim(),
                              opt2Ctrl.text.trim(),
                              opt3Ctrl.text.trim(),
                            ].where((o) => o.isNotEmpty).toList();
                            if (questionCtrl.text.trim().isEmpty ||
                                options.length < 2) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Enter a question and at least 2 options',
                                  ),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ApiService.createPoll({
                                'question': questionCtrl.text.trim(),
                                'options': options,
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(ApiService.friendlyError(e)),
                                    backgroundColor: g.danger,
                                  ),
                                );
                              }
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
                        : const Text('Publish Poll'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      questionCtrl.dispose();
      opt1Ctrl.dispose();
      opt2Ctrl.dispose();
      opt3Ctrl.dispose();
    });
  }

  void _openBookAmenitySheet(Amenity amenity) {
    final g = context.griha;
    DateTime pickedDate = DateTime.now().add(const Duration(days: 1));
    String slot = 'Morning (9 AM - 12 PM)';
    final purposeCtrl = TextEditingController();
    bool saving = false;

    const slots = [
      'Morning (9 AM - 12 PM)',
      'Afternoon (1 PM - 4 PM)',
      'Evening (5 PM - 9 PM)',
    ];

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
                Text('Book ${amenity.name}',
                    style: AppTheme.display(ctx, size: 19)),
                if (amenity.location.isNotEmpty)
                  Text(
                    amenity.location,
                    style: TextStyle(fontSize: 12.5, color: g.textSecondary),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await showDatePicker(
                      context: ctx,
                      initialDate: pickedDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 180)),
                    );
                    if (res != null) setModalState(() => pickedDate = res);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 16),
                  label: Text(
                    'Date: ${DateFormat('yyyy-MM-dd').format(pickedDate)}',
                    style: AppTheme.tabular(const TextStyle()),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: slots.map((s) {
                    return ChoiceChip(
                      label: Text(s, style: const TextStyle(fontSize: 12)),
                      selected: slot == s,
                      onSelected: (_) => setModalState(() => slot = s),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: purposeCtrl,
                  decoration: InputDecoration(
                    labelText: 'Event / Purpose (optional)',
                    hintText: 'e.g. Family celebration',
                    prefixIcon: Icon(Icons.event_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setModalState(() => saving = true);
                            try {
                              await ApiService.createBooking({
                                'amenity_id': amenity.id,
                                'booking_date':
                                    DateFormat('yyyy-MM-dd').format(pickedDate),
                                'time_slot': slot,
                                'purpose': purposeCtrl.text.trim(),
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                              if (mounted) {
                                show3DSuccessDialog(
                                  context,
                                  title: 'Booking Confirmed',
                                  subtitle:
                                      '${amenity.name} reserved for ${DateFormat('yyyy-MM-dd').format(pickedDate)} ($slot).',
                                );
                              }
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(ApiService.friendlyError(e)),
                                    backgroundColor: g.danger,
                                  ),
                                );
                              }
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
                        : const Text('Confirm Booking'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(purposeCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Column(
      children: [
        Container(
          color: g.surface,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text('Polls', style: TextStyle(fontSize: 11)),
                  icon: Icon(Icons.how_to_vote_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('Spaces', style: TextStyle(fontSize: 11)),
                  icon: Icon(Icons.event_available_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 2,
                  label: Text('Docs', style: TextStyle(fontSize: 11)),
                  icon: Icon(Icons.folder_copy_rounded, size: 15),
                ),
                ButtonSegment(
                  value: 3,
                  label: Text('Market', style: TextStyle(fontSize: 11)),
                  icon: Icon(Icons.storefront_rounded, size: 15),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
        ),
        Expanded(
          child: _section == 2
              ? DocumentVaultView(member: widget.member)
              : _section == 3
                  ? MarketplaceView(member: widget.member)
                  : _loading
                      ? const GrihaShimmerList(itemCount: 3, cardHeight: 124)
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: _error != null
                              ? GrihaErrorState(message: _error!, onRetry: _load)
                              : _section == 0
                                  ? _buildPollsList()
                                  : _buildAmenitiesList(),
                        ),
        ),
      ],
    );
  }

  Widget _buildPollsList() {
    final g = context.griha;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      children: [
        if (widget.member.canManagePollsAmenities) ...[
          ElevatedButton.icon(
            onPressed: _openCreatePollSheet,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create Poll'),
          ),
          const SizedBox(height: 14),
        ],
        if (_polls.isEmpty)
          const SizedBox(
            height: 240,
            child: GrihaEmptyState(
              icon: Icons.how_to_vote_outlined,
              title: 'No polls active right now',
              subtitle: 'Society proposals and AGM votes will appear here.',
            ),
          )
        else
          ...List.generate(_polls.length, (i) {
            final p = _polls[i];
            final hasVoted = p.myVote != null;
            return Entrance3D(
              index: i,
              child: Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.question,
                              style: AppTheme.display(context, size: 16),
                            ),
                          ),
                          GrihaStatusBadge(
                            label: p.isClosed ? 'CLOSED' : 'OPEN',
                            color: p.isClosed ? g.textSecondary : g.success,
                            background:
                                p.isClosed ? g.background : g.successBg,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${p.totalVotes} household vote${p.totalVotes == 1 ? '' : 's'} · By ${p.createdBy}',
                        style: TextStyle(fontSize: 11.5, color: g.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      ...List.generate(p.options.length, (idx) {
                        final count =
                            idx < p.counts.length ? p.counts[idx] : 0;
                        final ratio = p.totalVotes == 0
                            ? 0.0
                            : (count / p.totalVotes);
                        final isMine = p.myVote == idx;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: (hasVoted || p.isClosed)
                                ? null
                                : () => _vote(p, idx),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isMine
                                    ? g.primary.withValues(alpha: 0.12)
                                    : g.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isMine ? g.primary : g.surfaceBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          p.options[idx],
                                          style: TextStyle(
                                            fontWeight: isMine
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: g.textPrimary,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      if (isMine) ...[
                                        Icon(Icons.check_circle_rounded,
                                            size: 16, color: g.primary),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        '${(ratio * 100).round()}% ($count)',
                                        style: AppTheme.tabular(
                                          TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: g.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 6,
                                      backgroundColor: g.surfaceBorder,
                                      color: isMine ? g.primary : g.info,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      if (widget.member.canManagePollsAmenities)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (!p.isClosed)
                              TextButton(
                                onPressed: () async {
                                  await ApiService.closePoll(p.id);
                                  await _load();
                                },
                                child: const Text('Close Poll'),
                              ),
                            TextButton(
                              onPressed: () async {
                                await ApiService.deletePoll(p.id);
                                await _load();
                              },
                              style: TextButton.styleFrom(
                                  foregroundColor: g.danger),
                              child: const Text('Delete'),
                            ),
                          ],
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

  Widget _buildAmenitiesList() {
    final g = context.griha;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      children: [
        Text('Bookable Spaces', style: AppTheme.display(context, size: 16)),
        const SizedBox(height: 10),
        ..._amenities.map(
          (a) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: g.infoBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.meeting_room_rounded, color: g.info),
              ),
              title: Text(a.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [a.location, a.bookingNote].where((s) => s.isNotEmpty).join(' · '),
                style: TextStyle(fontSize: 12, color: g.textSecondary),
              ),
              trailing: ElevatedButton(
                onPressed: () => _openBookAmenitySheet(a),
                style: ElevatedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: const Text('Book', style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text('Upcoming Bookings', style: AppTheme.display(context, size: 16)),
        const SizedBox(height: 10),
        if (_bookings.isEmpty)
          const SizedBox(
            height: 180,
            child: GrihaEmptyState(
              icon: Icons.event_busy_rounded,
              title: 'No amenity bookings yet',
              subtitle: 'Reserve a clubhouse or terrace slot above.',
            ),
          )
        else
          ..._bookings.map((b) {
            final canCancel = widget.member.canManagePollsAmenities ||
                b.houseno.toUpperCase() == widget.member.houseno.toUpperCase();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: g.successBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.event_available_rounded, color: g.success),
                ),
                title: Text(
                  '${b.amenityName} · ${b.bookingDate}',
                  style: AppTheme.tabular(
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
                subtitle: Text(
                  '${b.timeSlot} · Unit ${b.houseno}${b.purpose.isNotEmpty ? ' · ${b.purpose}' : ''}',
                  style: TextStyle(fontSize: 12, color: g.textSecondary),
                ),
                trailing: canCancel
                    ? IconButton(
                        tooltip: 'Cancel booking',
                        icon: Icon(Icons.cancel_outlined, color: g.danger),
                        onPressed: () async {
                          await ApiService.cancelBooking(b.id);
                          await _load();
                        },
                      )
                    : null,
              ),
            );
          }),
      ],
    );
  }
}
