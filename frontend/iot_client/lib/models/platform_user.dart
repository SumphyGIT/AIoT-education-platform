class PlatformUser {
  final int id;
  final String username;
  final String role;
  final String name;
  final String? className;
  final String? studentNo;
  final String? createdAt;

  PlatformUser({
    required this.id,
    required this.username,
    required this.role,
    required this.name,
    this.className,
    this.studentNo,
    this.createdAt,
  });

  factory PlatformUser.fromJson(Map<String, dynamic> json) {
    return PlatformUser(
      id: json['id'] ?? 0,
      username: json['username'] ?? '',
      role: json['role'] ?? 'student',
      name: json['name'] ?? '',
      className: json['className'],
      studentNo: json['studentNo'],
      createdAt: json['createdAt'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'role': role,
      'name': name,
      'className': className,
      'studentNo': studentNo,
    };
  }

  String get roleLabel {
    switch (role) {
      case 'admin': return '管理员';
      case 'teacher': return '教师';
      case 'student': return '学生';
      default: return role;
    }
  }
}
