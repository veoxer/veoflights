import 'package:flutter/material.dart';

import 'api.dart';
import 'strings.dart';
import 'theme.dart';

String errorText(BuildContext context, Object error) {
  final s = S.of(context);
  if (error is! ApiException) return s('serverError');
  return error.message ?? s(error.code == 'network' ? 'networkError' : 'serverError');
}

void showMessage(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Loads something, then shows it, or shows the error with a retry button.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.frame});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T value) builder;

  /// Wraps the progress and the error, when [builder] makes the whole page.
  final Widget Function(Widget child)? frame;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            const progress = Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
            return widget.frame?.call(progress) ?? progress;
          }
          if (snapshot.hasError) {
            final message = MessageView(
              icon: Icons.cloud_off_outlined,
              text: errorText(context, snapshot.error!),
              action: OutlinedButton(
                onPressed: () => setState(() => _future = widget.load()),
                child: Text(S.of(context)('retry')),
              ),
            );
            return widget.frame?.call(message) ?? message;
          }
          return widget.builder(context, snapshot.data as T);
        },
      );
}

class MessageView extends StatelessWidget {
  const MessageView({super.key, this.icon, this.mascot, this.title, required this.text, this.action});
  final IconData? icon;
  final Mood? mascot;
  final String? title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (mascot != null) Mascot(mascot!, size: 132) else Icon(icon, size: 40, color: Palette.muted),
            const SizedBox(height: 16),
            if (title != null) ...[
              Text(title!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
            ],
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Palette.muted, height: 1.45)),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ]),
        ),
      );
}

/// How the VeoFlights plane feels. [mark] has no outline, for dark backgrounds.
enum Mood { found, asleep, mark }

class Mascot extends StatelessWidget {
  const Mascot(this.mood, {super.key, this.size = 96});
  final Mood mood;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset('assets/brand/mascot-${mood.name}.png',
      width: size, height: size, filterQuality: FilterQuality.medium, excludeFromSemantics: true);
}

class Choice<T> {
  const Choice(this.value, this.label, {this.detail, this.icon, this.badge});
  final T value;
  final String label;
  final String? detail;
  final IconData? icon;

  /// A short text shown in place of an icon, such as a currency sign.
  final String? badge;
}

/// Asks for one of several values in a sheet. Returns null when it is closed without choosing.
Future<Choice<T>?> showChoices<T>(BuildContext context, String title, List<Choice<T>> choices, T? selected) =>
    showModalBottomSheet<Choice<T>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(children: [
                  for (final choice in choices)
                    _ChoiceRow(choice, selected: choice.value == selected, onTap: () => Navigator.pop(context, choice)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow(this.choice, {required this.selected, required this.onTap});
  final Choice<Object?> choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? const Color(0xFFFFF6D1) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                if (choice.icon != null || choice.badge != null) ...[
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration:
                        BoxDecoration(color: selected ? Palette.yellow : Palette.paper, shape: BoxShape.circle),
                    child: choice.icon != null
                        ? Icon(choice.icon, size: 21, color: Palette.ink)
                        : Text(choice.badge!,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(choice.label,
                        style: TextStyle(fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                    if (choice.detail != null)
                      Text(choice.detail!, style: const TextStyle(fontSize: 13, color: Palette.muted)),
                  ]),
                ),
                const SizedBox(width: 8),
                SizedBox(
                    width: 24, child: selected ? const Icon(Icons.check_circle, size: 22, color: Palette.ink) : null),
              ]),
            ),
          ),
        ),
      );
}

/// A white box with a thin outline.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Palette.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// "CMN → CDG", with the arrow following the reading direction.
class RouteTitle extends StatelessWidget {
  const RouteTitle(this.from, this.to, {super.key, this.style});
  final String from, to;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(from, style: style, overflow: TextOverflow.ellipsis)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward, size: 18)),
        Flexible(child: Text(to, style: style, overflow: TextOverflow.ellipsis)),
      ]);
}

class PriceText extends StatelessWidget {
  const PriceText(this.value, this.currency, {super.key, this.size = 20, this.color});
  final double value;
  final String currency;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: S.of(context).amount(value), style: TextStyle(fontSize: size, fontWeight: FontWeight.w700)),
          TextSpan(text: ' $currency', style: TextStyle(fontSize: size > 26 ? 15 : 12, fontWeight: FontWeight.w500)),
        ]),
        textDirection: TextDirection.ltr,
        style: TextStyle(color: color),
      );
}
