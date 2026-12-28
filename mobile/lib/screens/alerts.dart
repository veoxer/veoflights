import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  int _version = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final matched = AppState.of(context).takeMatchedAlert();
    if (matched == null) return;
    _version++;
    WidgetsBinding.instance.addPostFrameCallback((_) => _askAbout(matched));
  }

  /// After a notification: keep watching this price, or stop.
  Future<void> _askAbout(int id) async {
    if (!mounted) return;
    final api = AppState.of(context).api;
    final PriceAlert? alert;
    try {
      alert = (await api.alerts()).where((alert) => alert.id == id && alert.isActive).firstOrNull;
    } catch (_) {
      return; // The list below shows the error with a retry button.
    }
    if (alert == null || !mounted) return;
    final found = alert;
    final turnOff = await showModalBottomSheet<bool>(
        context: context, isScrollControlled: true, builder: (_) => _FoundSheet(found));
    if (turnOff == true && mounted) await _run(() => api.toggleAlert(id));
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) showMessage(context, errorText(context, error));
    }
    if (mounted) setState(() => _version++);
  }

  Future<void> _delete(PriceAlert alert) async {
    final s = S.of(context);
    final api = AppState.of(context).api;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s('deleteAlert')),
        content: Text(s('deleteAlertText')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s('cancel'))),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: Palette.danger),
              onPressed: () => Navigator.pop(context, true),
              child: Text(s('delete'))),
        ],
      ),
    );
    if (confirmed == true) await _run(() => api.deleteAlert(alert.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final api = AppState.of(context).api;
    return Scaffold(
      appBar: AppBar(title: Text(s('alerts'))),
      body: Loader<List<PriceAlert>>(
        key: ValueKey(_version),
        load: api.alerts,
        builder: (context, alerts) => alerts.isEmpty
            ? MessageView(
                mascot: Mood.asleep,
                title: s('noAlerts'),
                text: s('noAlertsText'),
                action: FilledButton(onPressed: () => AppState.of(context).showTab(0), child: Text(s('search'))))
            : RefreshIndicator(
                onRefresh: () async => setState(() => _version++),
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: alerts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _AlertCard(alerts[index],
                      onToggle: () => _run(() => api.toggleAlert(alerts[index].id)),
                      onDelete: () => _delete(alerts[index])),
                ),
              ),
      ),
    );
  }
}

class _FoundSheet extends StatelessWidget {
  const _FoundSheet(this.alert);
  final PriceAlert alert;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Center(child: Mascot(Mood.found, size: 128)),
          const SizedBox(height: 8),
          Text(s('priceFound'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Center(
              child: RouteTitle(alert.origin, alert.destination,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
          Text(s.alertDates(alert), textAlign: TextAlign.center, style: const TextStyle(color: Palette.muted)),
          const SizedBox(height: 10),
          if (alert.lastPrice != null)
            Center(child: PriceText(alert.lastPrice!, alert.currency, size: 32, color: Palette.low)),
          Text('${s('target')}: ${s.target(alert)}',
              textAlign: TextAlign.center, style: const TextStyle(color: Palette.muted)),
          const SizedBox(height: 18),
          Text(s('keepAlertText'), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(s('keepAlert'))),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => Navigator.pop(context, true), child: Text(s('turnOffAlert'))),
        ]),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard(this.alert, {required this.onToggle, required this.onDelete});
  final PriceAlert alert;
  final VoidCallback onToggle, onDelete;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget fact(String label, String value) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Palette.muted)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ]),
        );
    return Panel(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RouteTitle(alert.origin, alert.destination,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)))),
          Semantics(
              label: s(alert.isActive ? 'active' : 'paused'),
              child: Switch(value: alert.isActive, activeTrackColor: Palette.low, onChanged: (_) => onToggle())),
          IconButton(tooltip: s('delete'), onPressed: onDelete, icon: const Icon(Icons.delete_outline)),
        ]),
        Text(s.alertDates(alert), style: const TextStyle(color: Palette.muted)),
        const SizedBox(height: 12),
        Row(children: [
          fact(s('target'), s.target(alert)),
          fact(s('lastPrice'), alert.lastPrice == null ? '–' : s.money(alert.lastPrice!, alert.currency)),
        ]),
        const SizedBox(height: 10),
        Text(
            [
              if (!alert.isActive) s('paused'),
              alert.lastCheckedAt == null ? s('notChecked') : s('checkedAt', s.dateTime(alert.lastCheckedAt!)),
            ].join(' · '),
            style: const TextStyle(fontSize: 12, color: Palette.muted)),
      ]),
    );
  }
}
