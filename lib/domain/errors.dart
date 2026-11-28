// DOMAIN - one error type for everything the screens show. `message` is always safe to display.
// `code` lets a caller react to a specific case (for example 'suspended') without comparing text.
class AppException implements Exception {
  const AppException(this.message, {this.code = ''});
  final String message;
  final String code;

  @override
  String toString() => message;
}

const networkMessage = 'Could not reach the server. Check your connection and try again.';
const sessionEndedMessage = 'Your session ended. Please sign out and sign in again.';
const noPermissionMessage = 'You do not have permission to do this.';
