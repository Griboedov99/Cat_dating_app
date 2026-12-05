import 'package:material_ui/material_ui.dart';

import 'api.dart';

class Profile extends StatelessWidget {
  final Breed breed;
  final Cat? cat;
  const Profile({super.key, required this.breed, this.cat});
  @override
  Widget build(BuildContext context) {
    final facts = {
      if (breed.origin.isNotEmpty) 'Страна': breed.origin,
      ...breed.facts,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('О породе')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (cat case final c?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.memory(c.photo, fit: BoxFit.contain),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    breed.name,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  breed.description.isEmpty
                      ? 'Описание пока недоступно'
                      : breed.description,
                  style: const TextStyle(fontSize: 16, height: 1.45),
                ),
                const SizedBox(height: 20),
                for (final e
                    in cat == null ? facts.entries.take(4) : facts.entries)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    child: ListTile(
                      title: Text(e.key),
                      subtitle: SelectableText(e.value),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
