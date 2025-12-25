import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:db/models/user.dart';
import 'package:db/services/postgres_service.dart';
import 'package:db/widgets/record_card.dart';

class RecordsScreen extends StatefulWidget {
  final UserRole userRole;
  final String? initialFilter;

  const RecordsScreen({
    super.key,
    required this.userRole,
    this.initialFilter,
  });

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> with SingleTickerProviderStateMixin {
  final List<Map<String, dynamic>> _allRecords = [];
  List<Map<String, dynamic>> _displayedRecords = [];
  String _selectedTab = 'Все';
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;
  late TabController _tabController;

  final List<String> _tabs = [
    'Все',
    'Участники',
    'Мастер-классы',
    'Волонтёры',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _selectedTab = widget.initialFilter ?? 'Все';
    _tabController.index = _tabs.indexOf(_selectedTab);
    _loadRecords();
    _searchController.addListener(_applySearch);
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      setState(() {
        _selectedTab = _tabs[_tabController.index];
        _applyFilterAndSearch();
      });
    }
  }

  void _applySearch() {
    setState(() {
      _applyFilterAndSearch();
    });
  }

  void _applyFilterAndSearch() {
    List<Map<String, dynamic>> temp = List.from(_allRecords);

    if (_selectedTab != 'Все') {
      final targetType = switch (_selectedTab) {
        'Участники' => 'Участник',
        'Мастер-классы' => 'Мастер-класс',
        'Волонтёры' => 'Волонтёр',
        _ => '',
      };
      temp = temp.where((r) => r['type'] == targetType).toList();
    }

    if (_searchController.text.isNotEmpty) {
      final query = _searchController.text.toLowerCase();
      temp = temp.where((r) {
        return (r['title']?.toString() ?? '').toLowerCase().contains(query) ||
            (r['subtitle']?.toString() ?? '').toLowerCase().contains(query) ||
            (r['status']?.toString() ?? '').toLowerCase().contains(query);
      }).toList();
    }

    _displayedRecords = temp;
  }

  Future<void> _loadRecords() async {
  setState(() => _isLoading = true);
  _allRecords.clear();

  try {
    // 1. Участники — используем name_name, surname, fathername
    final participants = await PostgresService.executeQuery('''
      SELECT 
        p.id,
        TRIM(CONCAT(p.surname, ' ', p.name_name, ' ', COALESCE(p.fathername, ''))) AS title,
        'Участник' AS type,
        ei.educational_institution_name AS subtitle,
        CASE 
          WHEN p.participant_format = 'offline' THEN 'Очный (подтверждён)'
          WHEN p.participant_format = 'online' THEN 'Онлайн'
          ELSE 'Формат не указан'
        END AS status,
        CURRENT_DATE::text AS date,
        (
          SELECT ARRAY_AGG(mc.master_class_name)
          FROM participant_master_class pmc
          JOIN master_class mc ON pmc.master_class_id = mc.id
          WHERE pmc.participant_id = p.id
        ) AS badges
      FROM participant p
      JOIN educational_institution ei ON p.educational_institution_id = ei.id
      ORDER BY p.surname, p.name_name
      LIMIT 100
    ''');

    // 2. Мастер-классы — используем master_class_name
    final masterClasses = await PostgresService.executeQuery('''
      SELECT 
        mc.id,
        mc.master_class_name AS title,
        'Мастер-класс' AS type,
        COALESCE(LEFT(mc.description, 120) || '...', 'Описание отсутствует') AS subtitle,
        'Активен' AS status,
        'Аудитория №' || mc.auditorium_number AS date,
        (
          SELECT ARRAY_AGG(t.surname || ' ' || t.name_name)
          FROM teacher_master_class tmc
          JOIN teacher t ON tmc.teacher_id = t.id
          WHERE tmc.master_class_id = mc.id
        ) AS badges
      FROM master_class mc
      ORDER BY mc.master_class_name
      LIMIT 50
    ''');

    // 3. Волонтёры — используем name_name, surname, fathername
    final volunteers = await PostgresService.executeQuery('''
      SELECT 
        v.id,
        TRIM(CONCAT(v.surname, ' ', v.name_name, ' ', COALESCE(v.fathername, ''))) AS title,
        'Волонтёр' AS type,
        f.faculty_name AS subtitle,
        'Курс ' || v.course AS status,
        CURRENT_DATE::text AS date,
        (
          SELECT ARRAY_AGG(mc.master_class_name)
          FROM volunteer_master_class vmc
          JOIN master_class mc ON vmc.master_class_id = mc.id
          WHERE vmc.volunteer_id = v.id
        ) AS badges
      FROM volunteer v
      JOIN faculty f ON v.faculty_id = f.id
      ORDER BY v.surname, v.name_name
      LIMIT 50
    ''');

    // Добавляем стили карточек
    for (var rec in participants) {
      rec['color'] = Colors.green[700];
      rec['icon'] = Icons.school;
    }
    for (var rec in masterClasses) {
      rec['color'] = Colors.blue[800];
      rec['icon'] = Icons.psychology;
    }
    for (var rec in volunteers) {
      rec['color'] = Colors.orange[800];
      rec['icon'] = Icons.volunteer_activism;
    }

    _allRecords.addAll(participants);
    _allRecords.addAll(masterClasses);
    _allRecords.addAll(volunteers);

    _applyFilterAndSearch();
  } catch (e) {
    print('Ошибка загрузки записей: $e');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Не удалось загрузить данные: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

  void _showDetails(Map<String, dynamic> record) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(record['title'] ?? 'Без названия'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Тип: ${record['type']}'),
              Text('Подзаголовок: ${record['subtitle'] ?? '—'}'),
              Text('Статус: ${record['status'] ?? '—'}'),
              Text('Дата/инфо: ${record['date'] ?? '—'}'),
              if (record['badges'] != null && (record['badges'] as List).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Wrap(
                    spacing: 8,
                    children: (record['badges'] as List)
                        .map((b) => Chip(label: Text(b.toString())))
                        .toList(),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть')),
        ],
      ),
    );
  }

  void _showEditDialog(Map<String, dynamic> record) async {
    final type = record['type'] as String?;
    if (type == null) return;

    final controllers = <String, TextEditingController>{};

    // Общие поля
    controllers['title'] = TextEditingController(text: record['title']?.toString() ?? '');
    controllers['subtitle'] = TextEditingController(text: record['subtitle']?.toString() ?? '');

    // Специфические поля
    switch (type) {
      case 'Участник':
        controllers['email'] = TextEditingController(text: await _getParticipantEmail(record['id']));
        controllers['phone'] = TextEditingController(text: await _getParticipantPhone(record['id']));
        break;

      case 'Мастер-класс':
        controllers['description'] = TextEditingController(text: await _getMasterClassDescription(record['id']));
        controllers['max_participants'] = TextEditingController(
            text: await _getMasterClassMaxParticipants(record['id']));
        break;

      case 'Волонтёр':
        controllers['course'] = TextEditingController(text: await _getVolunteerCourse(record['id']));
        break;
    }

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Редактировать: ${record['title']} ($type)'),
        content: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: controllers.entries.map((e) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TextField(
                    controller: e.value,
                    decoration: InputDecoration(
                      labelText: _formatFieldName(e.key),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          ElevatedButton(
            onPressed: () async {
              final updates = <String, dynamic>{};
              for (var e in controllers.entries) {
                updates[e.key] = e.value.text.trim();
              }

              bool success = false;
              switch (type) {
                case 'Участник':
                  success = await _updateParticipant(record['id'], updates);
                  break;
                case 'Мастер-класс':
                  success = await _updateMasterClass(record['id'], updates);
                  break;
                case 'Волонтёр':
                  success = await _updateVolunteer(record['id'], updates);
                  break;
              }

              if (success && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Запись обновлена'), backgroundColor: Colors.green),
                );
                Navigator.pop(context);
                await _loadRecords();
              } else if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Ошибка обновления'), backgroundColor: Colors.red),
                );
              }
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    // Очистка контроллеров
    for (var c in controllers.values) {
      c.dispose();
    }
  }


  Future<String> _getMasterClassDescription(int id) async {
    final r = await PostgresService.executeQuery(
      'SELECT description FROM master_class WHERE id = $id',
    );
    return r.isNotEmpty ? r.first['description']?.toString() ?? '' : '';
  }

  Future<String> _getMasterClassMaxParticipants(int id) async {
    final r = await PostgresService.executeQuery(
      'SELECT limitation_maximum_participants FROM master_class WHERE id = $id',
    );
    return r.isNotEmpty ? r.first['limitation_maximum_participants']?.toString() ?? '' : '';
  }

  Future<String> _getVolunteerCourse(int id) async {
  final rows = await PostgresService.executeQuery(
    'SELECT course FROM volunteer WHERE id = $id',
  );
  if (rows.isEmpty) return '';
  final value = rows.first['course'];
  return value?.toString() ?? ''; // .toString() безопасно только после проверки
}

// То же для других полей (пример для email и phone)
Future<String> _getParticipantEmail(int id) async {
  final rows = await PostgresService.executeQuery(
    'SELECT e_mail FROM participant WHERE id = $id',
  );
  if (rows.isEmpty) return '';
  final value = rows.first['e_mail'];
  return value?.toString() ?? '';
}

Future<String> _getParticipantPhone(int id) async {
  final rows = await PostgresService.executeQuery(
    'SELECT phone_number FROM participant WHERE id = $id',
  );
  if (rows.isEmpty) return '';
  final value = rows.first['phone_number'];
  return value?.toString() ?? '';
}

  // Функции обновления
  Future<bool> _updateParticipant(int id, Map<String, dynamic> updates) async {
  try {
    final title = updates['title']?.toString() ?? '';
    final titleParts = title.trim().split(RegExp(r'\s+'));
    final surname = titleParts.isNotEmpty ? titleParts[0] : null;
    final nameName = titleParts.length > 1 ? titleParts.skip(1).join(' ') : null;

    // Для class_number — валидные значения '1'–'11'
    final classValue = updates['class_number']?.toString()?.trim();
    final validClasses = ['1','2','3','4','5','6','7','8','9','10','11'];
    final finalClass = validClasses.contains(classValue) ? classValue : null;

    final query = '''
      UPDATE participant
      SET 
        name_name = COALESCE(@name_name, name_name),
        surname = COALESCE(@surname, surname),
        fathername = COALESCE(@fathername, fathername),
        e_mail = COALESCE(@e_mail, e_mail),
        phone_number = COALESCE(@phone_number, phone_number),
        class_number = COALESCE(@class_number::class_number_type, class_number)
      WHERE id = @id
    ''';

    await PostgresService.executeUpdate(query, {
      'name_name': nameName,
      'surname': surname,
      'fathername': updates['fathername']?.toString()?.trim(),
      'e_mail': updates['email']?.toString()?.trim(),
      'phone_number': updates['phone']?.toString()?.trim(),
      'class_number': finalClass,  // null → оставит старое
      'id': id,
    });
    return true;
  } catch (e) {
    print('Ошибка обновления участника: $e');
    return false;
  }
}

// Обновление мастер-класса
Future<bool> _updateMasterClass(int id, Map<String, dynamic> updates) async {
  try {
    final query = '''
      UPDATE master_class
      SET 
        master_class_name = COALESCE(@master_class_name, master_class_name),
        description = COALESCE(@description, description),
        limitation_maximum_participants = COALESCE(@limitation_maximum_participants::integer, limitation_maximum_participants)
      WHERE id = @id
    ''';

    final success = await PostgresService.executeUpdate(query, {
      'master_class_name': updates['title'],
      'description': updates['description'],
      'limitation_maximum_participants': int.tryParse(updates['max_participants']?.toString() ?? '0'),
      'id': id,
    });

    return success;
  } catch (e) {
    print('Ошибка обновления мастер-класса: $e');
    return false;
  }
}

// Обновление волонтёра
Future<bool> _updateVolunteer(int id, Map<String, dynamic> updates) async {
  try {
    final courseValue = updates['course']?.toString()?.trim() ?? '';

    // Проверяем, что значение подходит под ENUM course_type ('1'–'6')
    final validCourses = ['1', '2', '3', '4', '5', '6'];
    final finalCourse = validCourses.contains(courseValue) ? courseValue : null;

    final query = '''
      UPDATE volunteer
      SET 
        name_name = COALESCE(@name_name, name_name),
        surname = COALESCE(@surname, surname),
        fathername = COALESCE(@fathername, fathername),
        course = COALESCE(@course::course_type, course)
      WHERE id = @id
    ''';

    final title = updates['title']?.toString() ?? '';
    final titleParts = title.trim().split(RegExp(r'\s+'));
    final surname = titleParts.isNotEmpty ? titleParts[0] : null;
    final nameName = titleParts.length > 1 ? titleParts.skip(1).join(' ') : null;

    final params = {
      'name_name': nameName,
      'surname': surname,
      'fathername': updates['fathername']?.toString()?.trim(),
      'course': finalCourse,  // null если невалидное значение → оставит старое
      'id': id,
    };

    await PostgresService.executeUpdate(query, params);
    return true;
  } catch (e) {
    print('Ошибка обновления волонтёра: $e');
    return false;
  }
}

  String _formatFieldName(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  void _deleteRecord(Map<String, dynamic> record) {
    // Можно реализовать позже
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Удаление пока не реализовано')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Container(
            color: Theme.of(context).primaryColor,
            child: TabBar(
              controller: _tabController,
              tabs: _tabs.map((t) => Tab(text: t)).toList(),
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Поиск...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: _searchController.clear,
                      )
                    : null,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _displayedRecords.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _searchController.text.isEmpty ? Icons.inbox : Icons.search_off,
                              size: 80,
                              color: Colors.grey[400],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _searchController.text.isEmpty ? 'Нет записей' : 'Ничего не найдено',
                              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: _displayedRecords.length,
                        itemBuilder: (context, index) {
                          final record = _displayedRecords[index];
                          return RecordCard(
                            record: record,
                            userRole: widget.userRole,
                            onTap: () => _showDetails(record),
                            onEdit: (widget.userRole == UserRole.organizer ||
                                    widget.userRole == UserRole.moderator)
                                ? () => _showEditDialog(record)
                                : null,
                            onDelete: widget.userRole == UserRole.organizer
                                ? () => _deleteRecord(record)
                                : null,
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: (widget.userRole == UserRole.organizer ||
              widget.userRole == UserRole.moderator)
          ? FloatingActionButton(
              onPressed: _loadRecords,
              child: const Icon(Icons.refresh),
              tooltip: 'Обновить',
            )
          : null,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }
}