/// User profile model matching iOS `User.swift` and `public.users` table.
class SkyTrailsUser {
  final String userId;
  final String name;
  final String gender;
  final String email;
  final String profilePhoto;

  const SkyTrailsUser({
    required this.userId,
    required this.name,
    required this.gender,
    required this.email,
    required this.profilePhoto,
  });

  factory SkyTrailsUser.fromJson(Map<String, dynamic> json) {
    return SkyTrailsUser(
      userId: (json['user_id'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? 'User').toString(),
      gender: (json['gender'] ?? 'Not Specified').toString(),
      email: (json['email'] ?? '').toString(),
      profilePhoto: (json['profilePhoto'] ?? json['profile_photo'] ?? 'defaultProfile').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'name': name,
        'gender': gender,
        'email': email,
        'profilePhoto': profilePhoto,
      };

  Map<String, dynamic> toSupabaseRow() => {
        'user_id': userId,
        'name': name,
        'gender': gender,
        'email': email,
        'profile_photo': profilePhoto,
      };

  SkyTrailsUser copyWith({
    String? name,
    String? gender,
    String? email,
    String? profilePhoto,
  }) {
    return SkyTrailsUser(
      userId: userId,
      name: name ?? this.name,
      gender: gender ?? this.gender,
      email: email ?? this.email,
      profilePhoto: profilePhoto ?? this.profilePhoto,
    );
  }
}
