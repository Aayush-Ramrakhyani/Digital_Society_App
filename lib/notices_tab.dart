/*
 * notices_tab.dart
 *
 * Displays society notices with a 3D perspective coverflow carousel for
 * recent highlights, live search filtering with working clear controller,
 * staggered 3D card entrances, shimmer loading, and tap-to-read detail sheet.
 */

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'api_service.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class NoticesTab extends StatefulWidget {
  final VoidCallback? onOpenDues;
  const NoticesTab({super.key, this.onOpenDues});

  @override
  State<NoticesTab> createState() => _NoticesTabState();
}

class _NoticesTabState extends State<NoticesTab> {
  final _searchCtrl = TextEditingController();
  late final PageController _carouselCtrl;
  double _carouselPage = 0.0;

  List<Notice> _notices = [];
  List<Notice> _filtered = [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _carouselCtrl = PageController(viewportFraction: 0.86)
      ..addListener(() {
        if (mounted) {
          setState(() => _carouselPage = _carouselCtrl.page ?? 0.0);
        }
      });
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _carouselCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiService.getNotices();
      if (mounted) {
        setState(() {
          _notices = data;
          _applySearch(_search);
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

  void _applySearch(String q) {
    _search = q;
    final query = q.toLowerCase();
    _filtered = _notices
        .where(
          (n) =>
              n.head.toLowerCase().contains(query) ||
              n.content.toLowerCase().contains(query) ||
              n.issueBy.toLowerCase().contains(query),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    final highlights = _notices.take(3).toList();
    final showCarousel = _search.isEmpty && highlights.length > 1;

    return Column(
      children: [
        GrihaSearchHeader(
          controller: _searchCtrl,
          hintText: 'Search notices, announcements...',
          onChanged: (q) => setState(() => _applySearch(q)),
          trailingAction: widget.onOpenDues != null
              ? Tooltip(
                  message: 'View maintenance dues',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: widget.onOpenDues,
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: g.accentSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: g.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        color: g.warningFg,
                        size: 20,
                      ),
                    ),
                  ),
                )
              : null,
        ),
        if (!_loading && ApiService.lastNoticesFromCache && _error == null)
          Container(
            width: double.infinity,
            color: g.warningBg,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(Icons.offline_bolt_rounded, size: 15, color: g.warningFg),
                const SizedBox(width: 6),
                Text(
                  'Offline mode · showing cached notices',
                  style: TextStyle(fontSize: 11.5, color: g.warningFg),
                ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const GrihaShimmerList(itemCount: 4, cardHeight: 124)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _error != null
                      ? GrihaErrorState(message: _error!, onRetry: _load)
                      : _filtered.isEmpty
                      ? GrihaEmptyState(
                          icon: Icons.notifications_off_rounded,
                          title: _search.isNotEmpty
                              ? 'No notices match "$_search"'
                              : 'No notices posted yet',
                          subtitle: _search.isNotEmpty
                              ? 'Try another keyword or clear your search.'
                              : 'Pull down to check for committee updates.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(0, 10, 0, 108),
                          itemCount:
                              _filtered.length + (showCarousel ? 1 : 0),
                          itemBuilder: (_, idx) {
                            if (showCarousel && idx == 0) {
                              return _build3DCarousel(highlights);
                            }
                            final itemIdx = showCarousel ? idx - 1 : idx;
                            return Entrance3D(
                              index: itemIdx,
                              child: _NoticeCard(notice: _filtered[itemIdx]),
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }

  Widget _build3DCarousel(List<Notice> highlights) {
    final g = context.griha;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 17, color: g.accent),
              const SizedBox(width: 6),
              Text(
                'Latest Highlights',
                style: AppTheme.display(context, size: 16),
              ),
              const Spacer(),
              Text(
                'Swipe',
                style: TextStyle(fontSize: 11.5, color: g.textSecondary),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 158,
          child: PageView.builder(
            controller: _carouselCtrl,
            itemCount: highlights.length,
            itemBuilder: (_, i) {
              final diff = (_carouselPage - i);
              final scale = (1.0 - diff.abs() * 0.1).clamp(0.86, 1.0);
              final rotY = diff.clamp(-1.0, 1.0) * 0.24;
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(rotY)
                ..scaleByDouble(scale, scale, 1.0, 1.0);

              final n = highlights[i];
              return Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: GestureDetector(
                  onTap: () => showNoticeDetailSheet(context, n),
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 6),
                    padding: const EdgeInsets.all(18),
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
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: g.accent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'LATEST',
                                style: TextStyle(
                                  color: Color(0xFF18083B),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              n.date,
                              style: AppTheme.tabular(
                                TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          n.head,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.display(
                            context,
                            size: 17,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Expanded(
                          child: Text(
                            n.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.84),
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Icon(Icons.person_rounded,
                                size: 12,
                                color: Colors.white.withValues(alpha: 0.75)),
                            const SizedBox(width: 4),
                            Text(
                              n.issueBy,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.75),
                                fontSize: 11,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.arrow_forward_rounded,
                                size: 15,
                                color: Colors.white.withValues(alpha: 0.85)),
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
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(highlights.length, (i) {
            final active = math.max(0.0, 1.0 - (_carouselPage - i).abs());
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              height: 6,
              width: 6 + active * 14,
              decoration: BoxDecoration(
                color: Color.lerp(
                  g.divider,
                  g.primary,
                  active,
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
          child: Text(
            'All Notices',
            style: AppTheme.display(context, size: 16),
          ),
        ),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final Notice notice;
  const _NoticeCard({required this.notice});

  @override
  Widget build(BuildContext context) {
    final g = context.griha;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showNoticeDetailSheet(context, notice),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: g.infoBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.campaign_rounded, color: g.info, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      notice.head,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: g.textPrimary,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 18, color: g.textSecondary),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                notice.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: g.textSecondary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: g.divider),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded,
                      size: 13, color: g.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    notice.date,
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12, color: g.textSecondary),
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.person_rounded, size: 13, color: g.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    notice.issueBy,
                    style: TextStyle(fontSize: 12, color: g.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
