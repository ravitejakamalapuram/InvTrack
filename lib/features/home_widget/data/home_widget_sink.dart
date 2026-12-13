import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';

/// Where the home-screen widget's strings go. Android only: iOS is deferred.
abstract class HomeWidgetSink {
  /// Store [values] (keys: state, netWorth, next) and redraw the widget.
  Future<void> update(Map<String, String> values);
}

/// Hands the strings to the app's own Android code (no plugin), which keeps
/// them in app-private storage and redraws the widget.
class MethodChannelHomeWidgetSink implements HomeWidgetSink {
  static const _channel = MethodChannel('com.invtracker/home_widget');

  @override
  Future<void> update(Map<String, String> values) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('update', values);
    } on MissingPluginException {
      // Not running inside the Android app (a test, a headless run).
    } catch (e) {
      LoggerService.warn('Home-screen widget update failed', error: e);
    }
  }
}

final homeWidgetSinkProvider = Provider<HomeWidgetSink>(
  (ref) => MethodChannelHomeWidgetSink(),
);
