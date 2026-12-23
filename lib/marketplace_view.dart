/*
 * marketplace_view.dart
 *
 * Feature 7: Resident Marketplace / Classifieds & Lost-and-Found.
 * Embedded inside CommunityHubBody:
 * - Verified society residents and committee members can browse and publish
 *   For Sale, Giveaway, Lost & Found, Carpool, and Services listings.
 * - Direct tel: calling, category & My Posts filtering, status transitions
 *   (Open / Claimed / Closed), and owner/Committee moderation.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

const List<String> _kListingTypes = [
  'For Sale',
  'Giveaway',
  'Lost & Found',
  'Carpool',
  'Services',
];

class MarketplaceView extends StatefulWidget {
  final MemberCredential member;
  const MarketplaceView({super.key, required this.member});

  @override
  State<MarketplaceView> createState() => _MarketplaceViewState();
}

class _MarketplaceViewState extends State<MarketplaceView> {
  final _searchCtrl = TextEditingController();
  List<MarketplacePost> _posts = [];
  bool _loading = true;
  String? _error;
  String _selectedType = 'All';
  bool _mineOnly = false;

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
      final list = await ApiService.getMarketplacePosts(
        listingType: _selectedType == 'All' ? null : _selectedType,
      );
      if (!mounted) return;
      setState(() {
        _posts = list;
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

  List<MarketplacePost> get _filtered {
    final q = _searchCtrl.text.trim().toLowerCase();
    final myHouse = widget.member.houseno.toUpperCase();
    return _posts.where((p) {
      if (_mineOnly && p.houseno.toUpperCase() != myHouse) return false;
      if (q.isEmpty) return true;
      return p.title.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q) ||
          p.listingType.toLowerCase().contains(q) ||
          p.houseno.toLowerCase().contains(q) ||
          p.familyname.toLowerCase().contains(q);
    }).toList();
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'Giveaway':
        return Icons.card_giftcard_rounded;
      case 'Lost & Found':
        return Icons.find_in_page_rounded;
      case 'Carpool':
        return Icons.directions_car_rounded;
      case 'Services':
        return Icons.handyman_rounded;
      default:
        return Icons.sell_rounded;
    }
  }

  Future<void> _callPoster(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(Uri(scheme: 'tel', path: cleaned));
  }

  Future<void> _setStatus(MarketplacePost post, String status) async {
    try {
      await ApiService.updateMarketplaceStatus(post.id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${post.title}" marked $status')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiService.friendlyError(e)),
          backgroundColor: context.griha.danger,
        ),
      );
    }
  }

  Future<void> _confirmDelete(MarketplacePost post) async {
    final g = context.griha;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Listing?'),
        content: Text('Delete "${post.title}" from the society board?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: g.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ApiService.deleteMarketplacePost(post.id);
      if (!mounted) return;
      await _load();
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

  void _openCreateSheet() {
    final g = context.griha;
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String listingType = _kListingTypes.first;
    bool saving = false;

    showModalBottomSheet<void>(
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
                Text(
                  'Post to Society Board',
                  style: AppTheme.display(ctx, size: 19),
                ),
                Text(
                  'Visible only to verified residents of your society',
                  style: TextStyle(fontSize: 12, color: g.textSecondary),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _kListingTypes.map((t) {
                    return ChoiceChip(
                      label: Text(t),
                      selected: listingType == t,
                      onSelected: (_) => setModalState(() => listingType = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'Title',
                    hintText: listingType == 'Lost & Found'
                        ? 'e.g. Found car key near Gate 1'
                        : 'e.g. Kids Bicycle / Study Table',
                    prefixIcon: Icon(Icons.title_rounded, color: g.primary),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Details / Condition / Location',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (listingType == 'For Sale') ...[
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Price (₹)',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone (optional)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            if (titleCtrl.text.trim().length < 2) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Title is required'),
                                ),
                              );
                              return;
                            }
                            setModalState(() => saving = true);
                            try {
                              await ApiService.createMarketplacePost({
                                'listing_type': listingType,
                                'title': titleCtrl.text.trim(),
                                'description': descCtrl.text.trim(),
                                'price': listingType == 'For Sale'
                                    ? (double.tryParse(priceCtrl.text.trim()) ??
                                        0)
                                    : 0,
                                'contact_phone': phoneCtrl.text.trim(),
                              });
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setModalState(() => saving = false);
                              if (!ctx.mounted) return;
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(ApiService.friendlyError(e)),
                                  backgroundColor: g.danger,
                                ),
                              );
                            }
                          },
                    icon: const Icon(Icons.publish_rounded),
                    label: saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Publish Listing'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      descCtrl.dispose();
      priceCtrl.dispose();
      phoneCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final items = _filtered;
    final myHouse = widget.member.houseno.toUpperCase();

    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search classifieds, lost items, unit...',
          onChanged: (_) => setState(() {}),
          trailingAction: Tooltip(
            message: 'Post listing',
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _openCreateSheet,
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: g.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.add_business_rounded,
                    color: g.primary, size: 20),
              ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              FilterChip(
                label: const Text('My Posts'),
                selected: _mineOnly,
                onSelected: (v) => setState(() => _mineOnly = v),
              ),
              const SizedBox(width: 8),
              for (final t in ['All', ..._kListingTypes]) ...[
                ChoiceChip(
                  label: Text(t),
                  selected: _selectedType == t,
                  onSelected: (_) {
                    if (_selectedType == t) return;
                    setState(() => _selectedType = t);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 3, cardHeight: 118)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: _load)
                      : items.isEmpty
                          ? const GrihaEmptyState(
                              icon: Icons.storefront_outlined,
                              title: 'No listings found',
                              subtitle:
                                  'Tap + above to post items for sale, giveaways, carpools, or Lost & Found.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                              itemCount: items.length,
                              itemBuilder: (_, i) {
                                final p = items[i];
                                final isOwner =
                                    p.houseno.toUpperCase() == myHouse;
                                final canManage = isOwner ||
                                    widget.member.canModerateMarketplace;
                                final statusColor = p.isOpen
                                    ? g.success
                                    : p.status == 'Claimed'
                                        ? g.warningFg
                                        : g.textSecondary;
                                final statusBg = p.isOpen
                                    ? g.successBg
                                    : p.status == 'Claimed'
                                        ? g.warningBg
                                        : g.background;

                                return Entrance3D(
                                  index: i,
                                  child: Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  color: g.accentSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                                child: Icon(
                                                  _typeIcon(p.listingType),
                                                  color: g.accent,
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            p.title,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              fontSize: 14.5,
                                                              color:
                                                                  g.textPrimary,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 6),
                                                        GrihaStatusBadge(
                                                          label: p.status,
                                                          color: statusColor,
                                                          background: statusBg,
                                                        ),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      '${p.listingType}'
                                                      '${p.price > 0 ? ' · ₹${NumberFormat('#,##0').format(p.price)}' : (p.listingType == 'Giveaway' ? ' · Free' : '')}'
                                                      ' · Unit ${p.houseno} (${p.familyname})',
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
                                          if (p.description.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            Text(
                                              p.description,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: g.textPrimary,
                                                height: 1.38,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                p.createdAt,
                                                style: AppTheme.tabular(
                                                  TextStyle(
                                                    fontSize: 11.5,
                                                    color: g.textSecondary,
                                                  ),
                                                ),
                                              ),
                                              if (p.contactPhone.isNotEmpty)
                                                OutlinedButton.icon(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  onPressed: () =>
                                                      _callPoster(
                                                          p.contactPhone),
                                                  icon: const Icon(
                                                    Icons.call_rounded,
                                                    size: 15,
                                                  ),
                                                  label: Text(p.contactPhone),
                                                ),
                                              if (canManage && p.isOpen)
                                                FilledButton.tonal(
                                                  style: FilledButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  onPressed: () => _setStatus(
                                                    p,
                                                    p.listingType ==
                                                            'Lost & Found'
                                                        ? 'Claimed'
                                                        : 'Closed',
                                                  ),
                                                  child: Text(
                                                    p.listingType ==
                                                            'Lost & Found'
                                                        ? 'Mark Claimed'
                                                        : 'Mark Closed',
                                                  ),
                                                ),
                                              if (canManage && !p.isOpen)
                                                OutlinedButton(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                  onPressed: () =>
                                                      _setStatus(p, 'Open'),
                                                  child: const Text('Reopen'),
                                                ),
                                              if (canManage)
                                                IconButton(
                                                  tooltip: 'Delete listing',
                                                  icon: Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    color: g.danger,
                                                    size: 19,
                                                  ),
                                                  onPressed: () =>
                                                      _confirmDelete(p),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
        ),
      ],
    );
  }
}
