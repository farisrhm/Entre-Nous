import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../application/providers.dart';
import '../data/supabase_wedding_repository.dart';
import 'push_service.dart';

class NotificationSettingsPanel extends ConsumerStatefulWidget {
  const NotificationSettingsPanel({super.key});
  @override
  ConsumerState<NotificationSettingsPanel> createState() =>
      _NotificationSettingsPanelState();
}

class _NotificationSettingsPanelState
    extends ConsumerState<NotificationSettingsPanel> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(pushServiceProvider)?.refresh(background: true));
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(pushServiceProvider);
    if (service == null) {
      final shared = ref.watch(repositoryProvider) is SupabaseWeddingRepository;
      return Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Notifications',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text(
              shared
                  ? 'Les notifications sont disponibles dans la version iOS de l’application.'
                  : 'Cette version n’utilise pas votre espace Supabase partagé. Les notifications ne peuvent pas être activées ici.',
            ),
          ],
        ),
      );
    }
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 28),
          Text(
            'Notifications',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const Text(
            'Retrouve ses pensées et ses nouveaux mots sur ton téléphone. Ces réglages sont enregistrés immédiatement pour ton compte.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Recevoir les notifications'),
            value: service.preferences['enabled'] == true,
            onChanged: service.busy ? null : service.setEnabled,
          ),
          if (service.preferences['enabled'] == true)
            for (final item in const [
              ('thought', 'Je pense à toi'),
              ('memory', 'Nouveaux souvenirs'),
              ('dua', 'Dou‘as pour moi'),
              ('letter', 'Lettres et ouvertures'),
              ('voucher', 'Bons et petites attentions'),
              ('sign', 'Nos petits signes'),
              ('quiz', 'Notre quiz : participation et révélation'),
              ('cinema', 'Notre cinéma : ajouts et choix à deux'),
              ('moment', 'L’instant de nous : signal et révélation'),
              ('word_game', 'Le mot mystère : nouveau mot et résultat'),
            ])
              if (service.preferences.containsKey(item.$1))
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.$2),
                  value: service.preferences[item.$1] == true,
                  onChanged: service.busy
                      ? null
                      : (value) => service.setCategory(item.$1, value),
                ),
          if (service.preferences['enabled'] == true) ...[
            const Divider(height: 32),
            Text(
              'Vos rendez-vous quotidiens',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'À l’heure de Paris. Le quiz ne te rappelle rien si tu as déjà terminé ; le cinéma attend qu’il reste une envie à voir.',
            ),
            for (final item in const [
              ('quiz', 'Rappel du quiz'),
              ('cinema', 'Rappel du cinéma'),
            ]) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.$2),
                value: service.preferences['${item.$1}_reminder'] == true,
                onChanged: service.busy
                    ? null
                    : (value) =>
                          service.setCategory('${item.$1}_reminder', value),
              ),
              if (service.preferences['${item.$1}_reminder'] == true)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule_outlined),
                  title: Text(
                    service.reminderTimes['${item.$1}_reminder_time'] ??
                        '20:00',
                  ),
                  subtitle: const Text('Heure de Paris'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: service.busy
                      ? null
                      : () async {
                          final parts =
                              (service.reminderTimes['${item.$1}_reminder_time'] ??
                                      '20:00')
                                  .split(':');
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: int.parse(parts[0]),
                              minute: int.parse(parts[1]),
                            ),
                            helpText: item.$2,
                          );
                          if (picked != null) {
                            await service.setReminderTime(
                              item.$1,
                              '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}',
                            );
                          }
                        },
                ),
            ],
          ],
          if (service.preferences['enabled'] == true &&
              !service.busy &&
              service.error == null)
            Text(
              service.deviceRegistered
                  ? 'Cet iPhone est enregistré pour recevoir ses notifications.'
                  : 'Cet iPhone n’est pas encore enregistré. Appuie sur Réessayer.',
            ),
          if (service.preferences['enabled'] == true &&
              !service.deviceRegistered &&
              !service.busy &&
              service.error == null)
            TextButton(
              onPressed: service.refresh,
              child: const Text('Réessayer'),
            ),
          if (service.busy) const LinearProgressIndicator(),
          if (service.error != null) ...[
            Text(
              service.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: service.busy ? null : service.retry,
              child: const Text('Réessayer'),
            ),
          ],
        ],
      ),
    );
  }
}
