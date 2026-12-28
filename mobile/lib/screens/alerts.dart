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
                icon: Icons.notifications_none,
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
