import '../../core/network/api_client.dart';
import '../models/runtime_settings.dart';
import 'envelope.dart';

/// The settings each microservice lets an administrator change: addresses, limits and feature switches. A value saved here
/// replaces the one from the service's .env file until it is reset. Passwords, secrets and API keys are not settings and
/// stay in .env.
class RuntimeSettingsRepository {
  RuntimeSettingsRepository(this._api, this._base);

  final ApiClient _api;
  final String _base;

  Future<ServiceSettings> load() async => ServiceSettings(unwrapMap(await _api.get(_base)));

  Future<RuntimeSetting> update(String key, String value) async =>
      RuntimeSetting(unwrapMap(await _api.put('$_base/${Uri.encodeComponent(key)}', body: <String, dynamic>{'value': value})));

  /// Goes back to the value from .env.
  Future<RuntimeSetting> reset(String key) async => RuntimeSetting(unwrapMap(await _api.delete('$_base/${Uri.encodeComponent(key)}')));
}
