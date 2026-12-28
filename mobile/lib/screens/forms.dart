import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

/// One input of a [SubmitForm]. Its value is passed on under [key].
class Field {
  const Field(this.key, this.label,
      {this.initial = '',
      this.help,
      this.secret = false,
      this.optional = false,
      this.lines = 1,
      this.keyboard,
      this.autofill,
      this.ltr = false})
      : toggle = false;

  const Field.toggle(this.key, this.label, {bool on = false, this.help})
      : initial = on ? 'true' : '',
        secret = false,
        optional = true,
        lines = 1,
        keyboard = null,
        autofill = null,
        ltr = false,
        toggle = true;

  final String key, label, initial;
  final String? help, autofill;
  final bool secret, optional, toggle, ltr;
  final int lines;
  final TextInputType? keyboard;
}

typedef Values = Map<String, String>;

/// Inputs with a button. Errors stay on the form; [clear] empties it after success.
class SubmitForm extends StatefulWidget {
  const SubmitForm(
      {super.key,
      required this.fields,
      required this.button,
      required this.onSubmit,
      this.danger = false,
      this.clear = false,
      this.outlined = false});
  final List<Field> fields;
  final String button;
  final Future<void> Function(Values values) onSubmit;
  final bool danger, clear, outlined;

  @override
  State<SubmitForm> createState() => _SubmitFormState();
}

class _SubmitFormState extends State<SubmitForm> {
  final _form = GlobalKey<FormState>();
  late final _controllers = {for (final field in widget.fields) field.key: TextEditingController(text: field.initial)};
  final _shown = <String>{};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit({for (final entry in _controllers.entries) entry.key: entry.value.text});
      if (!mounted) return;
      if (widget.clear) {
        for (final field in widget.fields) {
          _controllers[field.key]!.text = field.initial;
        }
      }
    } catch (error) {
      if (!mounted) return;
      _error = errorText(context, error);
    }
    setState(() => _busy = false);
  }

  Widget _input(S s, Field field) {
    final controller = _controllers[field.key]!;
    if (field.toggle) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.label),
        subtitle: field.help == null ? null : Text(field.help!),
        activeTrackColor: Palette.low,
        value: controller.text == 'true',
        onChanged: (on) => setState(() => controller.text = on ? 'true' : ''),
      );
    }
    final hidden = field.secret && !_shown.contains(field.key);
    return TextFormField(
      controller: controller,
      obscureText: hidden,
      minLines: field.lines,
      maxLines: field.lines,
      keyboardType: field.keyboard ?? (field.lines > 1 ? TextInputType.multiline : null),
      textDirection: field.ltr ? TextDirection.ltr : null,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: field.autofill == null ? null : [field.autofill!],
      decoration: InputDecoration(
        labelText: field.label,
        alignLabelWithHint: true,
        helperText: field.help,
        helperMaxLines: 4,
        suffixIcon: field.secret
            ? IconButton(
                tooltip: s(hidden ? 'showPassword' : 'hidePassword'),
                icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => hidden ? _shown.add(field.key) : _shown.remove(field.key)),
              )
            : null,
      ),
      validator: (value) => field.optional || value!.trim().isNotEmpty ? null : s('required'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Text(widget.button);
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          for (final field in widget.fields) ...[_input(S.of(context), field), const SizedBox(height: 14)],
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: Palette.danger)),
            const SizedBox(height: 14),
          ],
          widget.outlined
              ? OutlinedButton(onPressed: _busy ? null : _submit, child: child)
              : FilledButton(
                  style: widget.danger
                      ? FilledButton.styleFrom(backgroundColor: Palette.danger, foregroundColor: Colors.white)
                      : null,
                  onPressed: _busy ? null : _submit,
                  child: child),
        ]),
      ),
    );
  }
}

/// A page with a title and white sections.
class SectionsPage extends StatelessWidget {
  const SectionsPage({super.key, required this.title, required this.children, this.floatingButton});
  final String title;
  final List<Widget> children;
  final Widget? floatingButton;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        floatingActionButton: floatingButton,
        body: SafeArea(
          child: ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, floatingButton == null ? 32 : 96), children: [
            for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
          ]),
        ),
      );
}

class Section extends StatelessWidget {
  const Section({super.key, this.title, this.text, required this.child});
  final String? title, text;
  final Widget child;

  @override
  Widget build(BuildContext context) => Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) ...[
            Text(title!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
          ],
          if (text != null) ...[
            Text(text!, style: const TextStyle(color: Palette.muted, height: 1.45)),
            const SizedBox(height: 16),
          ],
          child,
        ]),
      );
}

Future<bool> confirm(BuildContext context, {required String title, required String text, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(title: Text(title), content: Text(text), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(S.of(context)('cancel'))),
        TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action, style: const TextStyle(color: Palette.danger))),
      ]),
    ) ??
    false;

void openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
