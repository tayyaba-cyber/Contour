
import 'package:flutter/material.dart';

import '../main.dart';
import '../widgets/common.dart';

class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key});

  @override
  State<RoutineScreen> createState() => _RoutineState();
}

class _RoutineState extends State<RoutineScreen> {
  Future<void> edit([Map? routine]) async {
    final values = await promptFields(
      context,
      routine == null
          ? 'Add to your routine'
          : 'Edit routine',
      [
        'Activity name',
        'Calories',
        'Time (HH:mm, 24h)',
      ],
      routine == null
          ? null
          : [
              '${routine['title']}',
              '${routine['kcal']}',
              '${routine['h'].toString().padLeft(2, '0')}:'
                  '${routine['m'].toString().padLeft(2, '0')}',
            ],
    );

    if (!mounted || values == null || values[0].isEmpty) {
      return;
    }

    final timeParts = values[2].split(':');

    final hour = int.tryParse(timeParts.first);
    final minute = timeParts.length > 1
        ? int.tryParse(timeParts[1])
        : 0;

    final kcal = int.tryParse(values[1]) ?? 0;

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        kcal < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter valid calories and a valid 24-hour time.',
          ),
        ),
      );
      return;
    }

    store.upsertRoutine(
      routine?['id'],
      values[0],
      kcal,
      hour,
      minute,
    );
  }

  IconData _icon(String title) {
    final text = title.toLowerCase();

    if (text.contains('walk') ||
        text.contains('exercise')) {
      return Icons.directions_walk;
    }

    if (text.contains('sleep') ||
        text.contains('bed')) {
      return Icons.nightlight_round;
    }

    if (text.contains('water') ||
        text.contains('tea')) {
      return Icons.local_drink;
    }

    if (text.contains('wake')) {
      return Icons.wb_sunny;
    }

    if (text.contains('egg') ||
        text.contains('meal') ||
        text.contains('roti') ||
        text.contains('biryani') ||
        text.contains('food')) {
      return Icons.restaurant;
    }

    return Icons.spa;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Your daily routine ♡'),
        actions: [
          IconButton(
            onPressed: () => edit(),
            icon: Icon(
              Icons.add_circle_outline,
              color: pink,
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, child) {
          final routines =
              List<Map>.from(store.d['routine']);

          final status = store.day(store.key())['st'];

          final completed = routines
              .where((item) => status[item['id']] == 'done')
              .length;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GlassCard(
                tint: const Color(0xFFF2E8FF),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'A routine made for you ✨',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      'Wake ${store.s['wake']}  ·  Sleep ${store.s['bed']}',
                      style: const TextStyle(
                        color: Color(0xFF987F9B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: routines.isEmpty
                          ? 0
                          : completed / routines.length,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: pink,
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$completed / ${routines.length} activities completed',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),

              sectionTitle(
                'Your timeline',
                subtitle:
                    'Tap the check to complete · long press to edit',
              ),

              for (final item in routines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: GestureDetector(
                    onLongPress: () => edit(item),
                    child: GlassCard(
                      child: Row(
                        children: [
                          Container(
                            width: 43,
                            height: 43,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE4EF),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(
                              _icon('${item['title']}'),
                              color: pink,
                            ),
                          ),
                          const SizedBox(width: 12),

                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item['title']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${TimeOfDay(
                                    hour: item['h'],
                                    minute: item['m'],
                                  ).format(context)} · ${item['kcal']} kcal',
                                  style: const TextStyle(
                                    color: Color(0xFF987F9B),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          IconButton(
                            onPressed: () {
                              store.setSt(
                                item['id'],
                                'done',
                              );
                            },
                            icon: Icon(
                              status[item['id']] == 'done'
                                  ? Icons.check_circle
                                  : Icons.circle_outlined,
                              color: status[item['id']] == 'done'
                                  ? const Color(0xFF79B88A)
                                  : pink,
                            ),
                          ),

                          PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') {
                                edit(item);
                              }

                              if (value == 'delete') {
                                store.delRoutine(item['id']);
                              }
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              const SizedBox(height: 10),

              FilledButton.icon(
                onPressed: () => edit(),
                icon: const Icon(Icons.add),
                label: const Text('Add routine activity'),
              ),
            ],
          );
        },
      ),
    );
  }
}
