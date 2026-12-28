import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

Future<void> showAlertSheet(BuildContext context, SearchQuery query, {double? suggested}) async {
  final saved = await showModalBottomSheet<bool>(
      context: context, isScrollControlled: true, builder: (_) => _AlertSheet(query, suggested));
  if (saved == true && context.mounted) showMessage(context, S.of(context)('alertSaved'));
}

class _AlertSheet extends StatefulWidget {
  const _AlertSheet(this.query, this.suggested);
  final SearchQuery query;
  final double? suggested;

  @override
  State<_AlertSheet> createState() => _AlertSheetState();
}

class _AlertSheetState extends State<_AlertSheet> {
  final _form = GlobalKey<FormState>();
  late final _max = TextEditingController(text: widget.suggested?.round().toString());
  final _min = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _max.dispose();
    _min.dispose();
    super.dispose();
  }

  static double? _fare(String text) => double.tryParse(text.trim().replaceAll(' ', '').replaceAll(',', '.'));

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppState.of(context).api.createAlert(widget.query, maxPrice: _fare(_max.text), minPrice: _fare(_min.text));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(context, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget field(TextEditingController controller, String label, {bool optional = false}) => TextFormField(
          controller: controller,
          decoration: InputDecoration(labelText: s(label), suffixText: widget.query.currency),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (value) =>
              optional && value!.trim().isEmpty || (_fare(value!) ?? 0) > 0 ? null : s('fareInvalid'),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(s('watchPrice'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(s('watchText'), style: const TextStyle(color: Palette.muted)),
            const SizedBox(height: 18),
            field(_max, 'maxFare'),
            const SizedBox(height: 12),
            field(_min, 'minFare', optional: true),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Palette.danger)),
            ],
            const SizedBox(height: 18),
            FilledButton(onPressed: _busy ? null : _save, child: Text(s('saveAlert'))),
          ]),
        ),
      ),
    );
  }
}
