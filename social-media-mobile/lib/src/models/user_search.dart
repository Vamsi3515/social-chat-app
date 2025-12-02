class UserSearch {
  final String username; 
  final String fullName;

  const UserSearch({required this.username, required this.fullName});

  String get initials {
    final parts = fullName.split(' ');
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

const mockUsers = <UserSearch>[
  UserSearch(username: '@sarah_wilson', fullName: 'Sarah Wilson'),
  UserSearch(username: '@mike_j', fullName: 'Mike Johnson'),
  UserSearch(username: '@emma_davis', fullName: 'Emma Davis'),
  UserSearch(username: '@olivia_b', fullName: 'Olivia Brown'),
  UserSearch(username: '@noah_s', fullName: 'Noah Smith'),
  UserSearch(username: '@liam_r', fullName: 'Liam Roberts'),
];
