class CallModel {
  final String id;
  final String name;
  final String timeAgo;
  final CallType type;
  final bool missed;

  const CallModel({required this.id, required this.name, required this.timeAgo, required this.type, this.missed = false});
}

enum CallType { audio, video }

const mockCalls = <CallModel>[
  CallModel(id: 'c1', name: 'Mike Johnson', timeAgo: 'Yesterday', type: CallType.video, missed: false),
  CallModel(id: 'c2', name: 'Sarah Wilson', timeAgo: 'Mon', type: CallType.audio, missed: true),
  CallModel(id: 'c3', name: 'Emma Davis', timeAgo: 'Today', type: CallType.audio, missed: false),
  CallModel(id: 'c4', name: 'Alex Green', timeAgo: '2 days ago', type: CallType.video, missed: false),
];
