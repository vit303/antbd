enum UserRole {
  organizer('Организатор'),
  moderator('Модератор'),
  teacher('Преподаватель'),
  participant('Участник'),
  volunteer('Волонтёр'),
  dictantResponsible('Ответственный за диктант'),
  guest('Гость');

  final String displayName;
  const UserRole(this.displayName);

  static UserRole fromPgUsername(String username) {
    return switch (username.toLowerCase()) {
      'conference_organizer' => UserRole.organizer,
      'section_moderator' => UserRole.moderator,
      'master_class_teacher' => UserRole.teacher,
      'school_participant' => UserRole.participant,
      'conference_volunteer' => UserRole.volunteer,
      'admin_user' => UserRole.organizer,
      'dictant_responsible' => UserRole.dictantResponsible,
      _ => UserRole.guest,
    };
  }
}

class User {
  final String id;
  final String username;
  final String fullName;
  final UserRole role;
  final String email;

  User({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    this.email = '',
  });

  factory User.fromPgLogin(String username) {
    final role = UserRole.fromPgUsername(username);
    final fullName = switch (username.toLowerCase()) {
      'conference_organizer' => 'Организатор мероприятия',
      'section_moderator' => 'Модератор секции',
      'master_class_teacher' => 'Преподаватель мастер-класса',
      'school_participant' => 'Школьник-участник',
      'conference_volunteer' => 'Волонтёр мероприятия',
      'dictant_responsible' => 'Ответственный за диктант',
      'admin_user' => 'Администратор',
      _ => 'Гость',
    };

    return User(
      id: 'pg_$username',
      username: username,
      fullName: fullName,
      role: role,
      email: '$username@neti.ru',
    );
  }

  factory User.guest() {
    return User(
      id: '0',
      username: 'guest',
      fullName: 'Гостевой пользователь',
      role: UserRole.guest,
      email: 'guest@neti.ru',
    );
  }
}