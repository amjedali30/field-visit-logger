import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'visits.dart';
import 'visit_provider.dart';

class LogVisit extends StatefulWidget {
  const LogVisit({super.key});
  @override
  State<LogVisit> createState() => _LogVisitState();
}

class _LogVisitState extends State<LogVisit> {
  final form = GlobalKey<FormState>();
  String shop = '', outcome = '', note = '';
  bool saving = false;

  Future<void> submit() async {
    if (saving || !form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() => saving = true);
    try {
      await context.read<VisitProvider>().save(Visit(shop, outcome, note));
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save locally. Please retry.')),
      );
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Log visit')),
      body: SafeArea(
        child: Form(
          key: form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  enabled: !saving,
                  decoration: const InputDecoration(labelText: 'Shop name'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter a shop name'
                      : null,
                  onSaved: (v) => shop = v!.trim(),
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Outcome'),
                  isExpanded: true,
                  items: [
                    for (final value in [
                      'Order placed',
                      'No order',
                      'Shop closed',
                      'Follow-up required',
                    ])
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  validator: (v) => v == null ? 'Choose an outcome' : null,
                  onChanged: saving ? null : (v) => outcome = v!,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    alignLabelWithHint: true,
                  ),
                  minLines: 3,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  onSaved: (v) => note = v!.trim(),
                ),
                const SizedBox(height: 24),
                const Text('Saved on this device, even when offline.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(saving ? 'Saving…' : 'Save visit'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
