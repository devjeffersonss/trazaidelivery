import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';

Future<String?> chooseSaleWindow(BuildContext context, String? initial) {
  final t = AppServices.i18n.t;
  String start = initial?.split('-').first ?? '11:00';
  String end = initial?.split('-').last ?? '15:00';
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        Future<void> pick(bool opening) async {
          final parts = (opening ? start : end).split(':');
          final value = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(
              hour: int.parse(parts.first),
              minute: int.parse(parts.last),
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(alwaysUse24HourFormat: true),
              child: child!,
            ),
          );
          if (!context.mounted || value == null) return;
          final time =
              '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
          update(() {
            if (opening) {
              start = time;
            } else {
              end = time;
            }
          });
        }

        return AlertDialog(
          title: Text(t('menu_window')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (label, from, to) in [
                      ('window_lunch', '11:00', '15:00'),
                      ('window_dinner', '18:00', '23:00'),
                      ('window_happy', '17:00', '20:00'),
                    ])
                      ChoiceChip(
                        label: Text(t(label)),
                        selected: start == from && end == to,
                        onSelected: (_) => update(() {
                          start = from;
                          end = to;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pick(true),
                        child: Text(start),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.arrow_forward_rounded),
                    ),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => pick(false),
                        child: Text(end),
                      ),
                    ),
                  ],
                ),
                Text(t('window_hint')),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: Text(t('window_all')),
            ),
            FilledButton(
              onPressed: start == end
                  ? null
                  : () => Navigator.pop(context, '$start-$end'),
              child: Text(t('filter_apply')),
            ),
          ],
        );
      },
    ),
  );
}
