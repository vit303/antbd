import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../services/postgres_service.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final TextEditingController _sqlController = TextEditingController();

  List<Map<String, dynamic>> result = [];
  bool isLoading = false;
  String error = '';

  // 3 готовых запроса, адаптированных под схему из ЛР
  final List<String> _predefinedQueries = [
    // 1. Все участники
    """
    SELECT * FROM participant;
    """,

    // 2. Рейтинг предпочтений мастер-классов (по приоритетам)
    """
    SELECT 
      mc.name AS master_class_name,
      COUNT(pmc.participant_id) AS participants_count,
      AVG(pmc.priority) AS avg_priority
    FROM Master_class mc
    LEFT JOIN Participant_master_class pmc ON mc.id = pmc.master_class_id
    GROUP BY mc.name
    ORDER BY avg_priority DESC NULLS LAST
    """,

    // 3. Участники из определённого города с учебным заведением и результатами диктанта
    """
    SELECT 
      p.surname || ' ' || p.name || ' ' || COALESCE(p.middle_name, '') AS fio,
      c.city_name,
      ei.name AS educational_institution,
      p.class,
      p.participation_format,
      d.result AS dictation_result
    FROM Participant p
    JOIN City c ON p.city_id = c.id
    JOIN Educational_institution ei ON p.educational_institution_id = ei.id
    LEFT JOIN Dictation d ON p.id = d.participant_id
    WHERE c.city_name = 'Новосибирск'
    ORDER BY p.surname
    """,
  ];

  final List<String> _queryNames = [
    'Все участники',
    'Рейтинг предпочтений мастер-классов',
    'Участники из Новосибирска (с учебным заведением и диктантом)',
  ];

  @override
  void initState() {
    super.initState();
    _sqlController.text = _predefinedQueries[0];
  }

  Future<void> _executeQuery() async {
    final query = _sqlController.text.trim();
    if (query.isEmpty) {
      setState(() => error = 'Введите SQL-запрос');
      return;
    }

    setState(() {
      isLoading = true;
      error = '';
      result = [];
    });

    try {
      final data = await PostgresService.executeQuery(query);
      setState(() => result = data);
    } catch (e) {
      setState(() => error = 'Ошибка выполнения запроса: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _exportToCsv() async {
    if (result.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет данных для экспорта')),
      );
      return;
    }

    final List<List<dynamic>> csvData = [
      result.first.keys.toList(), // Заголовки
      ...result.map((row) => row.values.toList()),
    ];

    final String csv = const ListToCsvConverter().convert(csvData);

    final directory = await getApplicationDocumentsDirectory();
    final path = '${directory.path}/query_result.csv';
    final file = File(path);
    await file.writeAsString(csv);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Экспортировано в $path')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Документы и запросы'),
        actions: [
          if (result.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.download),
              onPressed: _exportToCsv,
              tooltip: 'Экспорт в CSV',
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButton<int>(
              isExpanded: true,
              hint: const Text('Выберите готовый запрос'),
              value: null,
              items: _queryNames.asMap().entries.map((e) {
                return DropdownMenuItem(value: e.key, child: Text(e.value));
              }).toList(),
              onChanged: (index) {
                if (index != null) {
                  _sqlController.text = _predefinedQueries[index];
                  result = [];
                  error = '';
                }
              },
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _sqlController,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'SQL-запрос (только SELECT)',
                border: OutlineInputBorder(),
                hintText: 'Введите свой запрос...',
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : _executeQuery,
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Выполнить запрос'),
              ),
            ),

            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(error, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              ),

            const SizedBox(height: 10),

            Expanded(
              child: result.isEmpty
                  ? Center(
                      child: Text(
                        error.isEmpty ? 'Результаты появятся после выполнения запроса' : '',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SingleChildScrollView(
                        child: DataTable(
                          headingRowHeight: 56,
                          columns: result.first.keys
                              .map((key) => DataColumn(
                                    label: Text(key.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold)),
                                  ))
                              .toList(),
                          rows: result
                              .map((row) => DataRow(
                                    cells: row.values
                                        .map((v) => DataCell(Text(v?.toString() ?? '', overflow: TextOverflow.ellipsis)))
                                        .toList(),
                                  ))
                              .toList(),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sqlController.dispose();
    super.dispose();
  }
}