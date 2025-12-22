class ApiConfig {
  // Change these values when your laptop IP or ports change.
  static const String baseUrl = 'http://192.168.31.74:8080/api';
  static const String wsUrl = 'http://192.168.31.74:8082/ws';
  // Backend endpoints for call integration
  static const String agoraTokenEndpoint = '$baseUrl/calls/token';
  static const String callLogEndpoint = '$baseUrl/calls';
}
