import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/router.dart';
import 'app/supabase_config.dart';
import 'app/theme.dart';
import 'data/notifications/reminder_notification_service.dart';
import 'l10n/app_localizations.dart';
import 'presentation/providers.dart';
import 'presentation/sms_providers.dart';
import 'presentation/widgets/app_lock_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final reminders = ReminderNotificationService();
  unawaited(reminders.initialize());
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  runApp(
    ProviderScope(
      overrides: [
        reminderNotificationServiceProvider.overrideWithValue(reminders),
      ],
      child: const TakaTrackerApp(),
    ),
  );
}

class TakaTrackerApp extends ConsumerWidget {
  const TakaTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    ref.watch(smsAutoScanProvider); // silent no-op unless SMS sync is on
    final themeMode = ref.watch(themeModeProvider);
    final localeCode = ref.watch(localeCodeProvider);
    final appLockEnabled = ref.watch(appLockEnabledProvider);
    final appLockService = ref.watch(appLockServiceProvider);

    ref.listen<AsyncValue<List<ScheduledReminder>>>(
      scheduledRemindersProvider,
      (_, next) {
        final list = next.asData?.value;
        if (list != null) {
          unawaited(
            ref.read(reminderNotificationServiceProvider).syncReminders(list),
          );
        }
      },
    );

    return MaterialApp.router(
      title: 'Taka Tracker',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: lightTheme(),
      darkTheme: darkTheme(),
      locale: Locale(localeCode),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
      builder: (context, child) => AppLockGate(
        enabled: appLockEnabled,
        lockService: appLockService,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
