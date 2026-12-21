import 'dart:async';

import 'ss_response.dart';

/// Events delivered through [SSEmitter].
enum SSEmitterEvent {
  /// A preference update reached the server; the response's `body` is the
  /// full, current preference data.
  preferencesUpdated,

  /// A preference update failed; the response's error fields say why.
  preferencesError,
}

/// Delivers preference events from the native SDK. Get it as
/// `SuprSend.emitter`.
class SSEmitter {
  SSEmitter._(this._onListen);

  final void Function() _onListen;

  final Map<SSEmitterEvent, StreamController<PreferenceResponse>> _controllers =
      {
    for (final event in SSEmitterEvent.values)
      event: StreamController<PreferenceResponse>.broadcast(),
  };

  /// Calls [callback] each time [event] occurs, until the returned
  /// subscription is cancelled.
  StreamSubscription<PreferenceResponse> on(
    SSEmitterEvent event,
    void Function(PreferenceResponse response) callback,
  ) =>
      stream(event).listen(callback);

  /// The stream of [event], for use with `StreamBuilder` or `listen`.
  Stream<PreferenceResponse> stream(SSEmitterEvent event) {
    _onListen();
    return _controllers[event]!.stream;
  }
}

/// Package-internal (not exported): creates the emitter. [onListen] runs each
/// time a stream is requested, so native events reach Dart.
SSEmitter createEmitter(void Function() onListen) => SSEmitter._(onListen);

/// Package-internal (not exported): feeds a native `preferencesEvent` call to
/// [emitter].
void dispatchPreferenceEvent(SSEmitter emitter, Object? arguments) {
  final args = arguments is Map ? arguments : const <dynamic, dynamic>{};
  final event = switch (args['event']) {
    'preferencesUpdated' => SSEmitterEvent.preferencesUpdated,
    'preferencesError' => SSEmitterEvent.preferencesError,
    _ => null,
  };
  if (event == null) return;
  final response = args['response'];
  emitter._controllers[event]!
      .add(PreferenceResponse.fromMap(response is Map ? response : null));
}
