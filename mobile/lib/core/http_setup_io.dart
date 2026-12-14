import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Phone networking: drop idle connections before a mobile network or proxy silently does (reusing a dead one is
/// what turned a short pause into "You're offline"), and give a new connection 10 s to open.
void configureHttp(Dio dio) {
  dio.httpClientAdapter = IOHttpClientAdapter(createHttpClient: () {
    return HttpClient()
      ..idleTimeout = const Duration(seconds: 8)
      ..connectionTimeout = const Duration(seconds: 10)
      ..maxConnectionsPerHost = 8;
  });
}
