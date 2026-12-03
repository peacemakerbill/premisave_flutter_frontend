import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A readable error from the backend (or from the network).
///
/// The auth-service answers errors in three shapes:
///   {"status":400,"message":"..."}                      most errors
///   {"status":400,"errors":{"field":"message"}}         bean validation
///   {"status":..., "message":..., "details":...}        ApiException with details
/// The C2B Hakikisha service answers {"errorMessage": "..."}, which is read as well.
class ApiException implements Exception {
  ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const <String, String>{},
    this.isNetwork = false,
    this.code,
    this.next,
  });

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;
  final bool isNetwork;

  /// The service's stable error code, such as ACCOUNT_EXISTS, when it sent one.
  final String? code;

  /// What the service says to do next, such as CONFIRM_LINK or CONFIRM_EMAIL, when it sent one.
  final String? next;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isRateLimited => statusCode == 429;

  String? fieldError(String field) => fieldErrors[field];

  @override
  String toString() => message;

  /// Converts anything thrown by Dio (or elsewhere) into an [ApiException].
  static ApiException from(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) return _fromDio(error);
    return ApiException(_clean(error.toString()));
  }

  static ApiException _fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          'The server took too long to respond. Check your connection and try again.',
          isNetwork: true,
        );
      case DioExceptionType.connectionError:
        return ApiException(
          'Cannot reach the server. Check your internet connection and the server address.',
          isNetwork: true,
        );
      case DioExceptionType.cancel:
        return ApiException('The request was cancelled.');
      default:
        break;
    }

    final status = e.response?.statusCode;
    Object? data = e.response?.data;
    // A download asks for raw bytes, so its error body arrives as bytes too. Read them as text to get the server's message.
    if (data is List<int>) {
      try {
        data = utf8.decode(data, allowMalformed: true);
      } catch (_) {
        data = null;
      }
    }
    // A call made with a plain reply (see ApiClient.postPlain) hands back the error as JSON text. Read it as JSON.
    if (data is String && data.trimLeft().startsWith('{')) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    String? message;
    String? code;
    String? next;
    var fields = <String, String>{};

    if (data is Map) {
      final extra = data['data'];
      if (extra is Map) {
        code = extra['code']?.toString();
        next = extra['next']?.toString();
      }
      // A service may put its code beside the message, as the wallet does for GATEWAY_UNAVAILABLE.
      code ??= data['code']?.toString();
      next ??= data['next']?.toString();
      final errors = data['errors'];
      if (errors is Map) {
        fields = errors.map((k, v) => MapEntry(k.toString(), v.toString()));
        if (fields.isNotEmpty) message = fields.values.first;
      }
      final m = data['message'] ?? data['error'] ?? data['errorMessage'] ?? data['detail'];
      if (m != null && m.toString().trim().isNotEmpty) message = m.toString();
    } else if (data is String && data.trim().isNotEmpty && !data.trimLeft().startsWith('<')) {
      message = data.trim();
    }

    // A server fault carries internals (class names, stack text) that mean nothing to a person.
    // Keep them in the debug console and show a plain sentence instead.
    // A 503 is the one exception: the backend uses it for "try again shortly" with a message written for people.
    if (status != null && status >= 500 && status != 503) {
      if (message != null) debugPrint('Server error $status: $message');
      message = _fallbackFor(status);
    }
    // Some services hand back the text of an exception, with class names and a chain of causes. That is for the log, so the
    // person gets a plain sentence for the status instead, and the full text stays in the debug console.
    if (message != null && _looksTechnical(message)) {
      debugPrint('Server message ${status ?? ''}: $message');
      message = _fallbackFor(status);
    }
    message ??= _fallbackFor(status);
    return ApiException(message, statusCode: status, fieldErrors: fields, code: code, next: next);
  }

  static final RegExp _technical = RegExp(
    r'(Exception\b|org\.springframework|com\.fasterxml|com\.mongodb|java\.(lang|time|util|io)|Could not write JSON|nested exception|through reference chain|\n\s+at )',
  );

  /// Text meant for a log: the name of an exception, a package, or a message too long for a person to read.
  static bool _looksTechnical(String s) => s.length > 220 || _technical.hasMatch(s);

  static String _fallbackFor(int? status) {
    switch (status) {
      case 400:
        return 'The request was not accepted. Please check the details and try again.';
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have permission to do that.';
      case 404:
        return 'We could not find what you were looking for.';
      case 409:
        return 'That conflicts with something that already exists.';
      case 413:
        return 'That file is too large.';
      case 429:
        return 'Too many attempts. Please wait a moment and try again.';
      case 503:
        return 'The service is temporarily unavailable. Please try again shortly.';
      default:
        if (status != null && status >= 500) {
          return 'The server ran into a problem. Please try again shortly.';
        }
        return 'Something went wrong. Please try again.';
    }
  }

  static String _clean(String s) =>
      s.startsWith('Exception: ') ? s.substring('Exception: '.length) : s;
}
