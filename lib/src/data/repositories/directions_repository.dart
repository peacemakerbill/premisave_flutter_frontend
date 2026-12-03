import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../models/json_utils.dart';
import '../models/route_models.dart';

/// Finds routes between two points with an OSRM route finder (see AppConfig.routingUrl).
///
/// It has its own HTTP client, because the app's API client carries the sign in token, which must never be sent to a
/// third party.
class DirectionsRepository {
  DirectionsRepository({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              responseType: ResponseType.json,
              headers: kIsWeb ? null : <String, dynamic>{'User-Agent': 'Premisave-App/1.0'},
            ));

  final Dio _dio;

  /// Up to three routes from [from] to [to], the quickest first. Throws an [ApiException] with a sentence the person can
  /// act on when there is no route or the route finder cannot be reached.
  Future<List<RouteInfo>> routes(LatLng from, LatLng to, TravelMode mode, {CancelToken? cancelToken}) async {
    final base = AppConfig.routingUrl(mode.profile);
    final coords = '${from.longitude.toStringAsFixed(6)},${from.latitude.toStringAsFixed(6)};${to.longitude.toStringAsFixed(6)},${to.latitude.toStringAsFixed(6)}';
    try {
      final res = await _dio.get<dynamic>(
        '$base/route/v1/driving/$coords',
        queryParameters: const <String, dynamic>{'overview': 'full', 'geometries': 'geojson', 'steps': 'true', 'alternatives': 'true'},
        cancelToken: cancelToken,
      );
      final body = asMap(res.data);
      final code = strOr(body['code']);
      if (code == 'NoRoute') {
        throw ApiException('No ${mode.label.toLowerCase()} route was found between these two places.');
      }
      if (code != 'Ok') {
        throw ApiException('The route could not be worked out (${code.isEmpty ? 'no answer' : code}). Try again.');
      }
      final found = <RouteInfo>[
        for (final r in mapList(body['routes']).take(3))
          if (RouteInfo.fromOsrm(r, mode) case final info?) info,
      ];
      if (found.isEmpty) throw ApiException('No ${mode.label.toLowerCase()} route was found between these two places.');
      found.sort((a, b) => a.duration.compareTo(b.duration));
      return found;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      final status = e.response?.statusCode;
      if (status == 429) throw ApiException('The route service is busy. Wait a moment and try again.', statusCode: 429);
      if (status == 400 || status == 404) {
        throw ApiException('No ${mode.label.toLowerCase()} route was found between these two places.');
      }
      throw ApiException.from(e);
    }
  }
}
