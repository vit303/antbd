import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:db/services/postgres_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _isLoading = true;

  int totalParticipants = 0;
  int totalMasterClasses = 0;
  int totalVolunteers = 0;
  int totalDictants = 0;

  List<PieChartSectionData> roleDistribution = [];
  List<BarChartGroupData> participantsByMasterClass = [];
  List<String> masterClassNames = [];
  List<BarChartGroupData> topCities = [];
  List<String> cityNames = [];
  List<PieChartSectionData> teacherTitles = [];

  // Ключи для захвата графиков в PNG
  final GlobalKey _pieRoleKey = GlobalKey();
  final GlobalKey _barMasterClassKey = GlobalKey();
  final GlobalKey _barCityKey = GlobalKey();
  final GlobalKey _pieTeacherKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);

    try {
      // Основные показатели
      final participantResult =
          await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM participant');
      final masterClassResult =
          await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM master_class');
      final volunteerResult =
          await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM volunteer');
      final dictantResult =
          await PostgresService.executeQuery('SELECT COUNT(*) AS count FROM dictation');

      totalParticipants = int.tryParse(participantResult.first['count'].toString()) ?? 0;
      totalMasterClasses = int.tryParse(masterClassResult.first['count'].toString()) ?? 0;
      totalVolunteers = int.tryParse(volunteerResult.first['count'].toString()) ?? 0;
      totalDictants = int.tryParse(dictantResult.first['count'].toString()) ?? 0;

      // Распределение ролей (примерные значения — можно заменить реальным запросом)
      roleDistribution = [
        PieChartSectionData(
          value: totalParticipants.toDouble() * 0.75,
          color: Colors.blue,
          title: 'Участники',
          radius: 60,
          titleStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        PieChartSectionData(
          value: totalVolunteers.toDouble(),
          color: Colors.orange,
          title: 'Волонтёры',
          radius: 60,
          titleStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        PieChartSectionData(
          value: 8,
          color: Colors.green,
          title: 'Преподаватели',
          radius: 60,
          titleStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
        ),
        PieChartSectionData(
          value: 5,
          color: Colors.purple,
          title: 'Модераторы',
          radius: 60,
          titleStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
        ),
      ];

      // Реальные названия мастер-классов
      final mcResult = await PostgresService.executeQuery(
        'SELECT name FROM master_class ORDER BY id LIMIT 8',
      );
      masterClassNames = mcResult.map((row) => row['name'] as String).toList();

      // Участники по мастер-классам (примерная агрегация)
      final pmcResult = await PostgresService.executeQuery('''
  SELECT 
    mc.master_class_name AS name,
    COUNT(pmc.participant_id) AS count
  FROM master_class mc
  LEFT JOIN participant_master_class pmc ON mc.id = pmc.master_class_id
  GROUP BY mc.master_class_name
  ORDER BY count DESC
  LIMIT 8
''');

print('Результат запроса по МК: $pmcResult'); // ← добавь это для отладки

masterClassNames = pmcResult.map((row) => row['name'] as String).toList();

participantsByMasterClass = List.generate(pmcResult.length, (i) {
  final count = (pmcResult[i]['count'] as num?)?.toDouble() ?? 0.0;
  return BarChartGroupData(
    x: i,
    barRods: [
      BarChartRodData(
        toY: count,
        color: Colors.blue[700],
        width: 24,
        borderRadius: BorderRadius.circular(6),
      )
    ],
  );
});

// Если данных совсем нет — показываем тестовые/заглушки
if (participantsByMasterClass.isEmpty) {
  print('Нет данных по участникам МК → использую заглушки');
  masterClassNames = ['МК 1', 'МК 2', 'МК 3', 'МК 4', 'МК 5'];
  participantsByMasterClass = List.generate(5, (i) => BarChartGroupData(
    x: i,
    barRods: [BarChartRodData(toY: [10, 25, 18, 32, 15][i].toDouble(), color: Colors.blue)],
  ));
}
      // Топ городов
      final cityResult = await PostgresService.executeQuery('''
        SELECT 
          c.city_name,
          COUNT(p.id) AS count
        FROM participant p
        JOIN city c ON p.city_id = c.id
        GROUP BY c.city_name
        ORDER BY count DESC
        LIMIT 5
      ''');

      cityNames = cityResult.map((row) => row['city_name'] as String).toList();
      topCities = List.generate(cityResult.length, (i) {
        final count = cityResult[i]['count'] as num? ?? 0;
        return BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: count.toDouble(),
              color: Colors.teal,
              width: 26,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        );
      });

      // Примерные данные по учёным званиям преподавателей
      teacherTitles = [
        PieChartSectionData(value: 35, color: Colors.indigo, title: 'Канд. наук', radius: 50),
        PieChartSectionData(value: 25, color: Colors.deepPurple, title: 'Докт. наук', radius: 50),
        PieChartSectionData(value: 20, color: Colors.teal, title: 'Профессор', radius: 50),
        PieChartSectionData(value: 15, color: Colors.amber, title: 'Доцент', radius: 50),
        PieChartSectionData(value: 5, color: Colors.cyan, title: 'Без звания', radius: 50),
      ];
    } catch (e) {
      print('Ошибка загрузки аналитики: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _captureAndSaveChart(GlobalKey key, String fileName) async {
    try {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final directory = await getApplicationDocumentsDirectory();
      final path = '${directory.path}/$fileName.png';
      final file = File(path);
      await file.writeAsBytes(pngBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('График сохранён: $path')),
        );
      }
    } catch (e) {
      print('Ошибка сохранения графика: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Основные показатели
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            children: [
              _buildMetricCard('Участников', totalParticipants, Icons.school, Colors.blue),
              _buildMetricCard('Мастер-классов', totalMasterClasses, Icons.psychology, Colors.green),
              _buildMetricCard('Волонтёров', totalVolunteers, Icons.volunteer_activism, Colors.orange),
              _buildMetricCard('Диктантов', totalDictants, Icons.quiz, Colors.purple),
            ],
          ),

          const SizedBox(height: 32),

          // Распределение ролей
          _buildChartCard(
            title: 'Распределение ролей',
            key: _pieRoleKey,
            child: SizedBox(
              height: 260,
              child: PieChart(
                PieChartData(
                  sections: roleDistribution,
                  centerSpaceRadius: 50,
                  sectionsSpace: 4,
                ),
              ),
            ),
            onSave: () => _captureAndSaveChart(_pieRoleKey, 'role_distribution'),
          ),

          const SizedBox(height: 24),

          // Участники по мастер-классам
          _buildChartCard(
            title: 'Участники по мастер-классам',
            key: _barMasterClassKey,
            child: SizedBox(
              height: 300,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  barGroups: participantsByMasterClass,
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 60,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= masterClassNames.length) {
                            return const Text('');
                          }
                          return SideTitleWidget(
                            meta: meta, // ← Обязательный параметр в новых версиях fl_chart
                            space: 8,
                            child: Text(
                              masterClassNames[index],
                              style: const TextStyle(fontSize: 11),
                              textAlign: TextAlign.center,
                            ),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                    ),
                  ),
                  gridData: FlGridData(show: true),
                ),
              ),
            ),
            onSave: () => _captureAndSaveChart(_barMasterClassKey, 'participants_by_masterclass'),
          ),

          const SizedBox(height: 24),

          // Топ городов
          _buildChartCard(
            title: 'Топ городов по участникам',
            key: _barCityKey,
            child: SizedBox(
              height: 280,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  barGroups: topCities,
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 60,
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index < 0 || index >= cityNames.length) {
                            return const Text('');
                          }
                          return SideTitleWidget(
                            meta: meta, // ← Обязательный параметр
                            space: 8,
                            child: Text(
                              cityNames[index],
                              style: const TextStyle(fontSize: 11),
                              textAlign: TextAlign.center,
                            ),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                    ),
                  ),
                  gridData: FlGridData(show: true),
                ),
              ),
            ),
            onSave: () => _captureAndSaveChart(_barCityKey, 'top_cities'),
          ),

          const SizedBox(height: 24),

          // Учёные звания преподавателей
          _buildChartCard(
            title: 'Учёные звания преподавателей',
            key: _pieTeacherKey,
            child: SizedBox(
              height: 260,
              child: PieChart(
                PieChartData(
                  sections: teacherTitles,
                  centerSpaceRadius: 50,
                  sectionsSpace: 4,
                ),
              ),
            ),
            onSave: () => _captureAndSaveChart(_pieTeacherKey, 'teacher_titles'),
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String title, int value, IconData icon, Color color) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 12),
            Text(
              value.toString(),
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartCard({
    required String title,
    required GlobalKey key,
    required Widget child,
    required VoidCallback onSave,
  }) {
    return Card(
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            RepaintBoundary(key: key, child: child),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onSave,
                icon: const Icon(Icons.download, size: 18),
                label: const Text('Сохранить как PNG'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}