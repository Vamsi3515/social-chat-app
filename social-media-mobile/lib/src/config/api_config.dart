class ApiConfig {
  // AWS Deployment - Using deployed backend services on EC2
<<<<<<< HEAD
  static const String baseUrl = 'http://98.90.116.96:8080/api';
  // WebSocket bypasses API Gateway and connects directly to social-service on port 8082
  static const String wsUrl = 'http://98.90.116.96:8082/ws';
  
  // Base server URL for media/images (without /api suffix)
  static const String serverUrl = 'http://98.90.116.96:8080';
=======
  // static const String baseUrl = 'http://3.235.175.120:8080/api';
  // WebSocket bypasses API Gateway and connects directly to social-service on port 8082
  // static const String wsUrl = 'http://3.235.175.120:8082/ws';
  
  // Base server URL for media/images (without /api suffix)
  // static const String serverUrl = 'http://3.235.175.120:8080';
>>>>>>> 7742b1e05f86cd8215e886917805f242ccadd245
  
  // Local Development - Commented out
  static const String baseUrl = 'http://192.168.31.253:8080/api';
  static const String wsUrl = 'http://192.168.31.253:8082/ws';
  static const String serverUrl = 'http://192.168.31.253:8080';
  
  // Backend endpoints for call integration
  static const String agoraTokenEndpoint = '$baseUrl/calls/token';
  static const String callLogEndpoint = '$baseUrl/calls';
}