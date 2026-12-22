import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/database.dart';
import '../data/sms/sms_inbox.dart';
import '../data/sms/sms_ingestion_service.dart';
import 'providers.dart';

final smsInboxProvider = Provider<SmsInbox>((ref) => MethodChannelSmsInbox());

final smsIngestionServiceProvider = Provider<SmsIngestionService>((ref) {
  return SmsIngestionService(
    ref.watch(databaseProvider),
    ref.watch(smsInboxProvider),
  );
});

final pendingSmsProvider = StreamProvider<List<SmsMessage>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final rows in db.smsDao.watchPending()) {
    yield rows;
  }
});

/// Silent scan at app start when SMS sync is enabled. Never throws.
final smsAutoScanProvider = FutureProvider<void>((ref) async {
  try {
    await ref.read(smsIngestionServiceProvider).scan();
  } catch (_) {}
});
