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
  const MessageView({super.key, required this.icon, this.title, required this.text, this.action});
  final IconData icon;
  final String? title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 40, color: Palette.muted),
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
