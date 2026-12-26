import 'dart:js_interop';

@JS('tuktukShowForegroundNotification')
external void _showForegroundNotification(
  JSString title,
  JSString body,
  JSString? marketplaceJobId,
  JSString? scheduledAssignmentId,
  JSString? scheduledAssignmentKind,
  JSString? openScheduledOfferId,
);

@JS('tuktukSetJobAlertEnabled')
external void _setJobAlertEnabled(JSBoolean enabled);

@JS('tuktukPrepareJobAlertFromGesture')
external void _prepareJobAlertFromGesture();

@JS('tuktukPlayJobAlertSoundTest')
external void _playWebJobSoundTest();

void playWebJobSoundTest() {
  try {
    _playWebJobSoundTest();
  } catch (_) {
    // Testing audible volume is optional; the user controls device sound.
  }
}

void setWebJobAlertEnabled(bool enabled) {
  try {
    _setJobAlertEnabled(enabled.toJS);
  } catch (_) {}
}

void prepareWebJobAlertFromGesture() {
  try {
    _prepareJobAlertFromGesture();
  } catch (_) {}
}

void showWebForegroundNotification({
  required String title,
  required String body,
  String? marketplaceJobId,
  String? scheduledAssignmentId,
  String? scheduledAssignmentKind,
  String? openScheduledOfferId,
}) {
  try {
    _showForegroundNotification(title.toJS, body.toJS, marketplaceJobId?.toJS,
        scheduledAssignmentId?.toJS, scheduledAssignmentKind?.toJS,
        openScheduledOfferId?.toJS);
  } catch (_) {
    // Browser notification support is optional and cannot block the WebApp.
  }
}
