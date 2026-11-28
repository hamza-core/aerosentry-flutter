import '../domain/errors.dart';
import 'network_layer.dart';

// DATA - turns what the network layer throws into the AppException the screens show.
// Every repository call goes through guard(); `conflict` says what a 409 means for that call.
Future<T> guard<T>(Future<T> Function() work, {String? conflict, Map<int, String> overrides = const {}}) async {
  try {
    return await work();
  } on ApiException catch (e) {
    if (e.isNoConnection) throw const AppException(networkMessage, code: 'network');
    final status = e.status!;
    if (overrides.containsKey(status)) throw AppException(overrides[status]!, code: 'http$status');
    if (status == 401) throw const AppException(sessionEndedMessage, code: 'sessionEnded');
    if (status == 403) throw const AppException(noPermissionMessage, code: 'forbidden');
    if (status == 409 && conflict != null) throw AppException(conflict, code: 'conflict');
    throw AppException(e.message, code: 'http$status');
  }
}
