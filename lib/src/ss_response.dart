import 'dart:convert';

import 'preference_models.dart';

/// The result of an SDK call. Check [isSuccess], and read [errorType] and
/// [errorMessage] when it's `false`.
class SSResponse {
  /// `success` or `error`.
  final String status;

  /// HTTP status code, when a request was made.
  final int? statusCode;

  /// Error category when the call failed, e.g. `VALIDATION_ERROR`,
  /// `NETWORK_ERROR` or `UNSUPPORTED_ACTION`.
  final String? errorType;

  /// Human-readable error message when the call failed.
  final String? errorMessage;

  /// Creates a response.
  const SSResponse({
    required this.status,
    this.statusCode,
    this.errorType,
    this.errorMessage,
  });

  /// Whether the call succeeded.
  bool get isSuccess => status.toLowerCase() == 'success';

  /// Parses the map the native plugin replies with. A `null` map is a success.
  factory SSResponse.fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) {
      return const SSResponse(status: 'success');
    }
    return SSResponse(
      status: (map['status'] as String?) ?? 'success',
      statusCode: (map['statusCode'] as num?)?.toInt(),
      errorType: map['errorType'] as String?,
      errorMessage: map['errorMessage'] as String?,
    );
  }

  @override
  String toString() => 'SSResponse(status: $status, statusCode: $statusCode, '
      'errorType: $errorType, errorMessage: $errorMessage)';
}

/// Response carrying all preference data. On success [body] is the full,
/// current data.
class PreferenceResponse extends SSResponse {
  /// The data; `null` when the call failed.
  final PreferenceData? body;

  /// Creates a response.
  const PreferenceResponse({
    required super.status,
    super.statusCode,
    super.errorType,
    super.errorMessage,
    this.body,
  });

  /// Parses the map the native plugin replies with. A body that can't be
  /// parsed makes the response an error.
  factory PreferenceResponse.fromMap(Map<dynamic, dynamic>? map) {
    final (base, body) = _parse(map, PreferenceData.fromJson);
    return PreferenceResponse(
      status: base.status,
      statusCode: base.statusCode,
      errorType: base.errorType,
      errorMessage: base.errorMessage,
      body: body,
    );
  }
}

/// Response carrying one category.
class CategoryResponse extends SSResponse {
  /// The data; `null` when the call failed.
  final PreferenceCategory? body;

  /// Creates a response.
  const CategoryResponse({
    required super.status,
    super.statusCode,
    super.errorType,
    super.errorMessage,
    this.body,
  });

  /// Parses the map the native plugin replies with. A body that can't be
  /// parsed makes the response an error.
  factory CategoryResponse.fromMap(Map<dynamic, dynamic>? map) {
    final (base, body) = _parse(map, PreferenceCategory.fromJson);
    return CategoryResponse(
      status: base.status,
      statusCode: base.statusCode,
      errorType: base.errorType,
      errorMessage: base.errorMessage,
      body: body,
    );
  }
}

/// Response carrying a page of categories.
class CategoriesResponse extends SSResponse {
  /// The data; `null` when the call failed.
  final CategoriesData? body;

  /// Creates a response.
  const CategoriesResponse({
    required super.status,
    super.statusCode,
    super.errorType,
    super.errorMessage,
    this.body,
  });

  /// Parses the map the native plugin replies with. A body that can't be
  /// parsed makes the response an error.
  factory CategoriesResponse.fromMap(Map<dynamic, dynamic>? map) {
    final (base, body) = _parse(map, CategoriesData.fromJson);
    return CategoriesResponse(
      status: base.status,
      statusCode: base.statusCode,
      errorType: base.errorType,
      errorMessage: base.errorMessage,
      body: body,
    );
  }
}

// Native plugins send preference bodies as a JSON string. A body that can't be
// parsed turns the response into an error, like the native SDKs.
(SSResponse, T?) _parse<T>(
    Map<dynamic, dynamic>? map, T Function(Map<String, dynamic>) fromJson) {
  final base = SSResponse.fromMap(map);
  final body = map?['body'];
  if (body is! String || body.isEmpty) return (base, null);
  try {
    final decoded = json.decode(body);
    return (base, decoded is Map<String, dynamic> ? fromJson(decoded) : null);
  } catch (e) {
    return (
      SSResponse(
        status: 'error',
        statusCode: base.statusCode,
        errorType: 'UNKNOWN_ERROR',
        errorMessage: 'Invalid preference data: $e',
      ),
      null,
    );
  }
}
