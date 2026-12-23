/*
 * add_complaint_page.dart
 *
 * Form page for residents to file a new complaint. Includes quick category
 * chips, high-contrast guidance banner, optional image photo attachment via
 * multipart upload, and a 3D confirmation dialog upon submission.
 */

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'api_service.dart';
import 'theme.dart';
import 'utils/file_bytes_stub.dart'
    if (dart.library.io) 'utils/file_bytes_io.dart';
import 'widgets/griha_widgets.dart';

class AddComplaintPage extends StatefulWidget {
  final String houseno;
  const AddComplaintPage({super.key, required this.houseno});

  @override
  State<AddComplaintPage> createState() => _AddComplaintPageState();
}

class _AddComplaintPageState extends State<AddComplaintPage> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _photoPathCtrl = TextEditingController();
  bool _loading = false;
  String? _selectedCategory;
  String _priority = 'Medium';
  Uint8List? _photoBytes;
  String? _photoFilename;

  static const _priorities = [
    ('Low', '10d SLA'),
    ('Medium', '5d SLA'),
    ('High', '2d SLA'),
    ('Urgent', '1d SLA'),
  ];

  static const _categories = [
    'Water Supply',
    'Electricity',
    'Lift / Elevator',
    'Parking',
    'Cleanliness',
    'Security',
  ];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _photoPathCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPhotoFromPath() async {
    final path = _photoPathCtrl.text.trim();
    if (path.isEmpty) return;
    final bytes = await readLocalFileBytes(path);
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File not found or unreadable')),
      );
      return;
    }
    final name = path.split(RegExp(r'[/\\]')).last;
    setState(() {
      _photoBytes = bytes;
      _photoFilename = name.isEmpty ? 'complaint.png' : name;
    });
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    if (title.isEmpty || desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final complaintId = await ApiService.addComplaint({
        'houseno': widget.houseno,
        'title': title,
        'description': desc,
        'date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        'status': 'Pending',
        'priority': _priority,
      });
      if (complaintId != null &&
          _photoBytes != null &&
          _photoFilename != null) {
        await ApiService.uploadComplaintPhoto(
          complaintId,
          _photoBytes!,
          _photoFilename!,
        );
      }
      if (!mounted) return;
      await show3DSuccessDialog(
        context,
        title: 'Complaint Filed',
        subtitle:
            'Your issue for House ${widget.houseno} has been sent to the committee.',
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: ${ApiService.friendlyError(e)}'),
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
        title: const Text('New Complaint'),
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
                color: g.warningBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: g.warning.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.report_problem_rounded,
                      color: g.warningFg, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Select a category or describe your issue clearly so the committee can resolve it faster.',
                      style: TextStyle(
                        color: g.warningFg,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Quick Category',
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
              children: _categories.map((cat) {
                final sel = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: sel,
                  onSelected: (_) {
                    setState(() {
                      _selectedCategory = sel ? null : cat;
                      if (!sel && _titleCtrl.text.trim().isEmpty) {
                        _titleCtrl.text = '$cat issue';
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'Priority & Resolution SLA',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: g.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _priorities.map((p) {
                final label = p.$1;
                final sla = p.$2;
                final sel = _priority == label;
                return ChoiceChip(
                  label: Text('$label · $sla'),
                  selected: sel,
                  onSelected: (_) => setState(() => _priority = label),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: 'Complaint Title',
                hintText: 'e.g. Water supply pressure low',
                prefixIcon: Icon(Icons.title_rounded, color: g.primary),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _descCtrl,
              maxLines: 5,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                labelText: 'Description',
                hintText: 'Describe location, timing, and details...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _photoPathCtrl,
                    decoration: InputDecoration(
                      labelText: 'Photo File Path (optional)',
                      hintText: 'e.g. /storage/.../leak.jpg',
                      prefixIcon:
                          Icon(Icons.attach_file_rounded, color: g.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _loadPhotoFromPath,
                  child: const Text('Attach'),
                ),
              ],
            ),
            if (_photoBytes != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  children: [
                    Image.memory(
                      _photoBytes!,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: Colors.black54,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.close_rounded,
                              size: 16, color: Colors.white),
                          onPressed: () => setState(() {
                            _photoBytes = null;
                            _photoFilename = null;
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                label: const Text('Submit Complaint'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
