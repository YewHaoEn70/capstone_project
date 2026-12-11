import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/ocr/ocr_service.dart';
import '../../domain/models/parsed_document.dart';
import '../../domain/parser/receipt_parser.dart';
import '../income/income_page.dart';
import '../preview/preview_page.dart';
import '../recurring/recurring_page.dart';

/// Everything that adds data starts here.
class AddPage extends StatefulWidget {
  /// Inject a fake in tests; defaults to ML Kit.
  final OcrService? ocr;
  const AddPage({super.key, this.ocr});

  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> {
  late final OcrService _ocr = widget.ocr ?? MlKitOcrService();
  final _picker = ImagePicker();
  bool _busy = false;

  Future<void> _scan(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 90);
      if (file == null) return;
      setState(() => _busy = true);
      final text = await _ocr.extractText(file.path);
      final doc = ReceiptParser().parse(text.rows)..rawText = text.rows;
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PreviewPage(doc: doc, originalOcr: text.original),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Scan failed: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _manualExpense() {
    final n = DateTime.now();
    _push(
      PreviewPage(
        title: 'Add expense',
        manualEntry: true,
        doc: ParsedDocument(
          vendor: '',
          date: DateTime(n.year, n.month, n.day),
          items: [ParsedItem(name: '', amount: 0)],
        ),
      ),
    );
  }

  /// Hidden test shortcut: long-press the "Add" title.
  void _sample() => _push(
    PreviewPage(
      doc: ParsedDocument(
        vendor: 'Popular Bookstore',
        date: DateTime.now(),
        items: [
          ParsedItem(
            name: 'A4 Paper (5 reams)',
            amount: 6000,
            account: 'Study Supplies Expense',
          ),
          ParsedItem(
            name: 'Ballpoint pens',
            amount: 2500,
            account: 'Study Supplies Expense',
          ),
          ParsedItem(
            name: 'Stapler',
            amount: 1500,
            account: 'Study Supplies Expense',
          ),
        ],
        tax: 600,
        account: 'Study Supplies Expense',
      ),
    ),
  );

  Widget _option(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) => ListTile(
    leading: CircleAvatar(
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(icon, color: Theme.of(context).colorScheme.primary),
    ),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(onLongPress: _sample, child: const Text('Add')),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: () => Supabase.instance.client.auth.signOut(),
          ),
        ],
      ),
      body: _busy
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Reading document...'),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.document_scanner_outlined,
                          size: 32,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Scan a receipt or bill',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Reads the shop, date, items and total for you to check.',
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _scan(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('Take photo'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _scan(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library),
                            label: const Text('Choose from gallery'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _option(
                        Icons.edit_note,
                        'Add an expense',
                        'Enter a purchase or bill manually',
                        _manualExpense,
                      ),
                      const Divider(height: 1, indent: 72),
                      _option(
                        Icons.savings_outlined,
                        'Add income',
                        'Allowance, part-time job, scholarship',
                        () => _push(const IncomeForm()),
                      ),
                      const Divider(height: 1, indent: 72),
                      _option(
                        Icons.event_repeat,
                        'Monthly payments',
                        'Rent, car loan, insurance',
                        () => _push(const RecurringPage()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
