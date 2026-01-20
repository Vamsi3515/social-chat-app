class ApiConfig {
  // AWS Deployment - Using deployed backend services on EC2
  // static const String baseUrl = 'http://3.215.183.220:8080/api';
  // WebSocket bypasses API Gateway and connects directly to social-service on port 8082
  // static const String wsUrl = 'http://3.215.183.220:8082/ws';
  
  // Local Development - Commented out
  // static const String baseUrl = 'http://192.168.31.74:8080/api';
  // static const String wsUrl = 'http://192.168.31.74:8082/ws';
  static const String baseUrl = 'http://192.168.31.253:8080/api';
  static const String wsUrl = 'http://192.168.31.253:8082/ws';
  
  // Backend endpoints for call integration
  static const String agoraTokenEndpoint = '$baseUrl/calls/token';
  static const String callLogEndpoint = '$baseUrl/calls';
}