import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'profile.dart';

void main() => runApp(Kotiki(api: CatApi(http.Client())));
const coral = Color(0xffbc3855);
const ink = Color(0xff272438);
Widget mark(String id, Widget child) =>
    Semantics(identifier: id, key: ValueKey(id), child: child);

class Kotiki extends StatelessWidget {
  final CatApi api;
  const Kotiki({super.key, required this.api});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Кототиндер',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: coral,
        primary: coral,
        surface: const Color(0xfffff9f4),
      ),
      scaffoldBackgroundColor: const Color(0xfffff9f4),
    ),
    home: Home(api: api),
  );
}

typedef Load<T> = Future<({T? value, String? error})>;

// A request can fail before FutureBuilder subscribes on the next frame.
Load<T> load<T>(Future<T> request, {bool voting = false}) async {
  try {
    final value = await request;
    if (voting) await Future<void>.delayed(const Duration(milliseconds: 300));
    return (value: value, error: null);
  } catch (error) {
    return (value: null, error: explain(error));
  }
}

class Home extends StatefulWidget {
  final CatApi api;
  const Home({super.key, required this.api});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0, likes = 0;
  String? previous;
  late Load<Cat> cat;
  Load<List<Breed>>? catalog;

  @override
  void initState() {
    super.initState();
    cat = load(widget.api.next(null));
  }

  @override
  void dispose() {
    widget.api.client.close();
    super.dispose();
  }

  void vote(Cat current, bool like) {
    if (previous == current.url) return;
    setState(() {
      previous = current.url;
      if (like) likes++;
      // Keep rapid taps on the outgoing card from voting on its successor.
      cat = load(widget.api.next(current.url), voting: true);
    });
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 650),
          content: Text(like ? 'Лайк!' : 'Пропущено'),
        ),
      );
  }

  Future<void> editKey() async {
    String input = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ключ TheCatAPI'),
        content: TextField(
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            hintText: 'Вставьте ключ',
            helperText: 'Сохранится до закрытия приложения',
            helperMaxLines: 2,
          ),
          onChanged: (s) => input = s.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, input),
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    widget.api.key = result;
    setState(() {
      if (tab == 1) {
        catalog = load(widget.api.breeds());
      } else {
        cat = load(widget.api.next(previous));
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      centerTitle: false,
      title: Text(
        tab == 0 ? 'Кототиндер' : 'Породы',
        style: const TextStyle(fontWeight: FontWeight.w900, color: ink),
      ),
      actions: [
        mark(
          'like_counter',
          Chip(
            avatar: const Icon(Icons.favorite, color: coral, size: 18),
            label: Text('$likes'),
          ),
        ),
        IconButton(
          tooltip: 'Ключ TheCatAPI',
          onPressed: editKey,
          icon: const Icon(Icons.key_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: IndexedStack(
            index: tab,
            children: [
              result(
                cat,
                () => setState(() {
                  cat = load(widget.api.next(previous));
                }),
                card,
              ),
              if (catalog case final future?)
                result(
                  future,
                  () => setState(() {
                    catalog = load(widget.api.breeds());
                  }),
                  list,
                )
              else
                const SizedBox.shrink(),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      height: 68,
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() {
        tab = i;
        if (i == 1) catalog ??= load(widget.api.breeds());
      }),
      destinations: [
        const NavigationDestination(icon: Icon(Icons.pets), label: 'Коты'),
        NavigationDestination(
          icon: mark('breeds_tab', const Icon(Icons.menu_book_outlined)),
          label: 'Породы',
        ),
      ],
    ),
  );
  Widget result<T extends Object>(
    Load<T> future,
    VoidCallback retry,
    Widget Function(T) show,
  ) => FutureBuilder<({T? value, String? error})>(
    future: future,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Загрузка'),
        );
      }
      if (s.data?.value case final data?) return show(data);
      return problem(s.data?.error ?? 'Не удалось загрузить данные.', retry);
    },
  );
  Widget list(List<Breed> rows) => ListView.separated(
    padding: const EdgeInsets.all(16),
    itemCount: rows.length,
    separatorBuilder: (_, _) => const SizedBox(height: 8),
    itemBuilder: (_, i) {
      final b = rows[i];
      return ListTile(
        tileColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        leading: CircleAvatar(child: Text(b.name.substring(0, 1))),
        title: Text(b.name),
        subtitle: b.origin.isEmpty ? null : Text(b.origin),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => open(b),
      );
    },
  );
  void open(Breed breed, [Cat? c]) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Profile(breed: breed, cat: c),
    ),
  );
  Widget card(Cat c) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Column(
      children: [
        Expanded(
          child: Dismissible(
            key: ValueKey(c.url),
            direction: DismissDirection.horizontal,
            background: swipe(true),
            secondaryBackground: swipe(false),
            confirmDismiss: (direction) async {
              vote(c, direction == DismissDirection.startToEnd);
              return false;
            },
            child: mark(
              'cat_card',
              Semantics(
                button: true,
                label: 'Открыть сведения о породе',
                child: GestureDetector(
                  onTap: () => open(c.breed, c),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(c.photo, fit: BoxFit.cover),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xe514101d)],
                              stops: [.45, 1],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 20,
                          right: 18,
                          bottom: 20,
                          child: Row(
                            children: [
                              Expanded(
                                child: mark(
                                  'cat_breed_name',
                                  Text(
                                    c.breed.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 29,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.info_outline,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              mark(
                'dislike_button',
                IconButton.filled(
                  tooltip: 'Пропустить',
                  style: IconButton.styleFrom(
                    backgroundColor: ink,
                    padding: const EdgeInsets.all(15),
                  ),
                  onPressed: () => vote(c, false),
                  icon: const Icon(Icons.close, size: 30),
                ),
              ),
              mark(
                'like_button',
                IconButton.filled(
                  tooltip: 'Нравится',
                  style: IconButton.styleFrom(
                    padding: const EdgeInsets.all(15),
                  ),
                  onPressed: () => vote(c, true),
                  icon: const Icon(Icons.favorite, size: 30),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Widget swipe(bool like) => Container(
    alignment: like ? Alignment.centerLeft : Alignment.centerRight,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: like ? coral : ink,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Icon(
      like ? Icons.favorite : Icons.close,
      color: Colors.white,
      size: 40,
    ),
  );
}

Widget problem(String message, VoidCallback retry) => Center(
  child: SingleChildScrollView(
    padding: const EdgeInsets.all(32),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_rounded, size: 52, color: coral),
        const SizedBox(height: 18),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 17),
        ),
        const SizedBox(height: 20),
        mark(
          'retry_button',
          FilledButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Повторить'),
          ),
        ),
      ],
    ),
  ),
);
