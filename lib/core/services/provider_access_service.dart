import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Only an explicit success response enables the additional catalogs.
class ProviderAccessService {
  ProviderAccessService({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  static final configUri = Uri.parse(
    'https://drive.google.com/uc?export=download&id=1BUiRtSBOHAOvH5YhBpzdXdxqBdEG0fAQ',
  );

  Future<bool> check() async {
    try {
      final response = await _client
          .get(configUri)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return false;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data is Map<String, dynamic> && data['data'] == 'success';
    } catch (_) {
      return false;
    }
  }

  void close() => _client.close();
}

final providerAccessServiceProvider = Provider<ProviderAccessService>((ref) {
  final service = ProviderAccessService();
  ref.onDispose(service.close);
  return service;
});

final providerAccessProvider = FutureProvider<bool>((ref) {
  return ref.watch(providerAccessServiceProvider).check();
});

final additionalProvidersEnabledProvider = Provider<bool>((ref) {
  return ref.watch(providerAccessProvider).valueOrNull ?? false;
});
