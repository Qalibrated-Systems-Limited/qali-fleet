import 'package:intl/intl.dart';

import 'api_exception.dart';

/// What to tell the person when a call fails. Messages are written for
/// drivers on a small screen: short, and saying what to do next.
String errorText(Object error) {
  if (error is! ApiException) return 'Something went wrong. Try again.';
  switch (error.code) {
    case ApiException.network:
      return 'No connection to the server. Check the network and try again.';
    case 'INVALID_CODE':
      return 'That code is wrong, already used or expired. Ask the office for a new one.';
    case 'INVALID_DEVICE':
      return 'This phone is no longer registered. Ask the office to register it again.';
    case 'PIN_NOT_ALLOWED':
      return 'PIN sign-in only works on a company phone.';
    case 'INVALID_CREDENTIALS':
      return 'That does not match. Check and try again.';
    case 'PIN_LOCKED':
      final until = error.lockedUntil;
      return until == null
          ? 'Too many wrong PINs. Try again later.'
          : 'Too many wrong PINs. Try again after ${DateFormat.Hm().format(until)}.';
    case 'NO_COMPANY':
      return 'You do not have access to this company. Ask the office.';
    case 'COMPANY_INACTIVE':
      return 'This company is not active.';
    case 'RATE_LIMITED':
      return 'Too many attempts. Wait a minute and try again.';
    case 'SESSION_ENDED':
    case 'UNAUTHENTICATED':
      return 'You were signed out. Sign in again.';
    case 'FORBIDDEN':
      return 'Your role cannot do this.';
    case 'VALIDATION_ERROR':
      return error.message;
    default:
      return 'Something went wrong on the server. Try again.';
  }
}
