/*
 * add_notice_page.dart
 *
 * Form page for committee members to issue a new society notice. Features
 * quick template chips for common announcements, clean multiline text input,
 * adaptive Light/Dark styling, and a 3D confirmation dialog on publish.
 */

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'api_service.dart';
import 'theme.dart';
import 'widgets/griha_widgets.dart';

class AddNoticePage extends StatefulWidget {
  final String issuedBy;
  const AddNoticePage({super.key, required this.issuedBy});

  @override
  State<AddNoticePage> createState() => _AddNoticePageState();
}

class _AddNoticePageState extends State<AddNoticePage> {
  final _headCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  bool _loading = false;

  static const _templates = <String, String>{
    'Water Shutdown':
        'Overhead tank cleaning is scheduled tomorrow from 10:00 AM to 2:00 PM. Please store water in advance.',
    'Committee Meeting':
        'All residents are invited to the monthly society meeting at the clubhouse this Sunday at 10:30 AM.',
    'Maintenance Due':
        'Monthly society maintenance dues are open. Kindly clear pending dues via UPI in the Griha app before the 10th.',
    'Society Event':
        'Join your neighbors for our upcoming community gathering in the central courtyard this weekend!',
  };

  @override
  void dispose() {
    _headCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final head = _headCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (head.isEmpty || content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await ApiService.addNotice({
        'head': head,
        'content': content,
        'date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        'issue_by': widget.issuedBy,
      });
      if (!mounted) return;
      await show3DSuccessDialog(
        context,
        title: 'Notice Published',
        subtitle: 'All society residents can now view "$head".',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Issue Notice'),
        flexibleSpace: Container(decoration: g.headerDecoration),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: const [ThemeToggleButton()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: g.infoBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g.info.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  Icon(Icons.campaign_rounded, color: g.info, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Issuing as',
                          style: TextStyle(fontSize: 11, color: g.textSecondary),
                        ),
                        Text(
                          widget.issuedBy,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: g.info,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Quick Templates',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: g.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _templates.entries.map((entry) {
                return ActionChip(
                  avatar: Icon(Icons.bolt_rounded, size: 15, color: g.primary),
                  label: Text(entry.key, style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    setState(() {
                      _headCtrl.text = entry.key;
                      _contentCtrl.text = entry.value;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _headCtrl,
              decoration: InputDecoration(
                labelText: 'Notice Heading',
                hintText: 'e.g. Water supply shutdown notice',
                prefixIcon: Icon(Icons.title_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _contentCtrl,
              maxLines: 7,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                labelText: 'Content',
                hintText: 'Write the full notice here...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _loading ? null : _submit,
                icon: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: const Text('Issue Notice'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
