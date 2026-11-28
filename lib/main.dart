import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://mjwhnvuhhvsysxlzxjrh.supabase.co',
  );
  const key = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_FwtXHgp0TpSVbM8k_JecIw_TajUoedK',
  );
  await Supabase.initialize(url: url, anonKey: key);
  runApp(const AlabanzaApp());
}

class AlabanzaApp extends StatelessWidget {
  const AlabanzaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Alabanza Music',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF426B9A)),
      scaffoldBackgroundColor: const Color(0xFFF6F8FC),
    ),
    home: const MainScreen(),
  );
}

class Song {
  final String title, artist, key, category;
  const Song(this.title, this.artist, this.key, this.category);

  factory Song.fromMap(Map<String, dynamic> row) => Song(
    row['title'] as String? ?? 'Sin título',
    row['artist'] as String? ?? 'Artista desconocido',
    row['song_key'] as String? ?? '—',
    row['category'] as String? ?? 'Adoración',
  );
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int tab = 0;
  String query = '';
  List<Song> catalogue = [];
  bool loadingSongs = true;
  String? songsError;
  final title = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSongs();
  }

  Future<void> _loadSongs() async {
    if (mounted) setState(() { loadingSongs = true; songsError = null; });
    try {
      final rows = await Supabase.instance.client
          .from('songs')
          .select('title, artist, category, song_key')
          .eq('status', 'approved')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        catalogue = (rows as List)
            .map((row) => Song.fromMap(Map<String, dynamic>.from(row)))
            .toList();
        loadingSongs = false;
      });
    } catch (error) {
      if (!mounted) return;
      debugPrint('Alabanza Music - error cargando catálogo: $error');
      setState(() {
        songsError = 'Error al cargar el catálogo: $error';
        loadingSongs = false;
      });
    }
  }
  final artist = TextEditingController();
  final key = TextEditingController();
  final content = TextEditingController();

  @override
  void dispose() {
    title.dispose(); artist.dispose(); key.dispose(); content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_home(), _search(), _contribute(), _profile()];
    return Scaffold(
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), label: 'Aportar'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Perfil'),
        ],
      ),
    );
  }

  Widget _home() => CustomScrollView(slivers: [
    SliverToBoxAdapter(child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 46, height: 46, decoration: BoxDecoration(color: const Color(0xFFE5EDF8), borderRadius: BorderRadius.circular(15)), child: const Icon(Icons.music_note, color: Color(0xFF315D91), size: 28)),
          const SizedBox(width: 12),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ALABANZA', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2, fontSize: 17, color: Color(0xFF14233B))),
            Text('MUSIC', style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 3, fontSize: 10, color: Color(0xFF6682A6))),
          ]),
          const Spacer(), IconButton(onPressed: () => setState(() => tab = 3), icon: const Icon(Icons.account_circle_outlined)),
        ]),
        const SizedBox(height: 28),
        const Text('La música que une\na la iglesia.', style: TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w800, color: Color(0xFF14233B))),
        const SizedBox(height: 10),
        const Text('Encuentra canciones, tonos y recursos para tu próximo tiempo de alabanza.', style: TextStyle(color: Color(0xFF68778C), height: 1.45)),
        const SizedBox(height: 22),
        InkWell(onTap: () => setState(() => tab = 1), borderRadius: BorderRadius.circular(16), child: Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: const Row(children: [Icon(Icons.search, color: Color(0xFF6682A6)), SizedBox(width: 10), Text('Buscar canciones o artistas...', style: TextStyle(color: Color(0xFF9AA6B5)))]))),
        const SizedBox(height: 22),
        Container(width: double.infinity, padding: const EdgeInsets.all(21), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF203D64), Color(0xFF426B9A)]), borderRadius: BorderRadius.circular(22)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('PARA TU EQUIPO DE ALABANZA', style: TextStyle(color: Color(0xFFCFDDF0), fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.bold)),
          SizedBox(height: 10), Text('Prepara el repertorio\ncon propósito.', style: TextStyle(color: Colors.white, fontSize: 23, fontWeight: FontWeight.bold)),
          SizedBox(height: 12), Text('Canciones · Tonos · Acordes', style: TextStyle(color: Colors.white70, fontSize: 12)),
        ])),
        const SizedBox(height: 24),
        Row(children: [const Text('Canciones aprobadas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF14233B))), const Spacer(), TextButton(onPressed: _loadSongs, child: const Text('Actualizar'))]),
      ]),
    )),
    SliverToBoxAdapter(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: loadingSongs
          ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          : songsError != null
              ? Column(children: [
                  Text(songsError!, style: const TextStyle(color: Colors.red)),
                  TextButton(onPressed: _loadSongs, child: const Text('Reintentar')),
                ])
              : catalogue.isEmpty
                  ? const Padding(padding: EdgeInsets.all(18), child: Text('Todavía no hay canciones aprobadas. ¡Puedes ser de los primeros en aportar!'))
                  : const SizedBox.shrink(),
    )),
    if (!loadingSongs && songsError == null && catalogue.isNotEmpty)
      SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 16), sliver: SliverList(delegate: SliverChildBuilderDelegate((context, i) => _songTile(catalogue[i]), childCount: catalogue.length > 4 ? 4 : catalogue.length))),
  ]);

  Widget _search() {
    final found = catalogue.where((s) => '${s.title} ${s.artist} ${s.category}'.toLowerCase().contains(query.toLowerCase())).toList();
    return Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Explorar canciones', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Color(0xFF14233B))),
      const SizedBox(height: 8), const Text('Busca por título, artista o categoría.', style: TextStyle(color: Color(0xFF77869A))),
      const SizedBox(height: 18),
      TextField(onChanged: (v) => setState(() => query = v), decoration: InputDecoration(hintText: '¿Qué canción buscas?', prefixIcon: const Icon(Icons.search), filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      const SizedBox(height: 14),
      Expanded(child: loadingSongs ? const Center(child: CircularProgressIndicator()) : songsError != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(songsError!), TextButton(onPressed: _loadSongs, child: const Text('Reintentar'))])) : found.isEmpty ? const Center(child: Text('No hay canciones aprobadas que coincidan.')) : ListView(children: found.map(_songTile).toList())),
    ]));
  }

  Widget _songTile(Song song) => Card(color: Colors.white, elevation: 0, margin: const EdgeInsets.only(bottom: 10), child: ListTile(
    leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEAF0F8), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.music_note, color: Color(0xFF426B9A))),
    title: Text(song.title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text('${song.artist} · ${song.category}'),
    trailing: Chip(label: Text(song.key)),
    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SongDetail(song: song))),
  ));

  Widget _contribute() => ListView(padding: const EdgeInsets.all(22), children: [
    const Text('Aporta una canción', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Color(0xFF14233B))),
    const SizedBox(height: 8), const Text('Comparte recursos con la comunidad. Cada propuesta será revisada antes de publicarse.', style: TextStyle(color: Color(0xFF77869A), height: 1.45)),
    const SizedBox(height: 22),
    _field(title, 'Título de la canción'), const SizedBox(height: 12),
    _field(artist, 'Artista o ministerio'), const SizedBox(height: 12),
    _field(key, 'Tonalidad (opcional)'), const SizedBox(height: 12),
    _field(content, 'Letra, acordes o enlace (opcional)', lines: 5), const SizedBox(height: 18),
    FilledButton.icon(onPressed: _submitSong, icon: const Icon(Icons.send), label: const Text('Enviar para revisión')),
    const SizedBox(height: 10), const Center(child: Text('Publicación sujeta a moderación', style: TextStyle(fontSize: 12, color: Color(0xFF8A97A8)))),
  ]);

  Widget _field(TextEditingController c, String hint, {int lines = 1}) => TextField(controller: c, maxLines: lines, decoration: InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)));

  Widget _profile() {
    final user = _signedInUser;
    return Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Tu espacio', style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Color(0xFF14233B))),
      const SizedBox(height: 18),
      const CircleAvatar(radius: 34, backgroundColor: Color(0xFFE5EDF8), child: Icon(Icons.person, size: 36, color: Color(0xFF426B9A))),
      const SizedBox(height: 14),
      Text(user == null ? 'Bienvenido a Alabanza Music' : user.email ?? 'Cuenta conectada', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      Text(user == null ? 'Inicia sesión para enviar canciones y gestionar tus aportaciones.' : 'Tu cuenta ya puede enviar canciones para revisión.', style: const TextStyle(color: Color(0xFF77869A), height: 1.5)),
      const SizedBox(height: 22),
      if (user == null)
        FilledButton.icon(onPressed: _showAuthDialog, icon: const Icon(Icons.login), label: const Text('Iniciar sesión o registrarme'))
      else
        OutlinedButton.icon(onPressed: () async {
          await Supabase.instance.client.auth.signOut();
          if (mounted) setState(() {});
        }, icon: const Icon(Icons.logout), label: const Text('Cerrar sesión')),
      const SizedBox(height: 18),
      const ListTile(leading: Icon(Icons.favorite_border), title: Text('Canciones favoritas')),
      const ListTile(leading: Icon(Icons.queue_music), title: Text('Tus repertorios')),
      const ListTile(leading: Icon(Icons.cloud_upload_outlined), title: Text('Tus aportaciones')),
    ]));
  }

  User? get _signedInUser {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<void> _showAuthDialog() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tu cuenta'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: emailController, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Correo electrónico')),
          TextField(controller: passwordController, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña')),
        ]),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await Supabase.instance.client.auth.signInWithPassword(
                  email: emailController.text.trim(),
                  password: passwordController.text,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) setState(() {});
              } catch (error) {
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) _message('No se pudo iniciar sesión: $error');
              }
            },
            child: const Text('Iniciar sesión'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final response = await Supabase.instance.client.auth.signUp(
                  email: emailController.text.trim(),
                  password: passwordController.text,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) {
                  setState(() {});
                  _message(response.session == null
                      ? 'Cuenta creada. Revisa tu correo para confirmar el registro y después inicia sesión.'
                      : '¡Cuenta creada correctamente!');
                }
              } catch (error) {
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) _message('No se pudo crear la cuenta: $error');
              }
            },
            child: const Text('Crear cuenta'),
          ),
        ],
      ),
    );
    emailController.dispose();
    passwordController.dispose();
  }

  Future<void> _submitSong() async {
    if (title.text.trim().isEmpty) {
      _message('Escribe al menos el título de la canción.');
      return;
    }
    final user = _signedInUser;
    if (user == null) {
      setState(() => tab = 3);
      _message('Primero inicia sesión o crea una cuenta desde tu perfil.');
      return;
    }
    try {
      await Supabase.instance.client.from('songs').insert({
        'title': title.text.trim(),
        'artist': artist.text.trim().isEmpty ? null : artist.text.trim(),
        'song_key': key.text.trim().isEmpty ? null : key.text.trim(),
        'lyrics': content.text.trim().isEmpty ? null : content.text.trim(),
        'submitted_by': user.id,
        'status': 'pending',
      });
      title.clear();
      artist.clear();
      key.clear();
      content.clear();
      if (mounted) _message('¡Canción enviada! Quedará pendiente hasta que sea revisada.');
    } catch (error) {
      if (mounted) _message('No se pudo enviar. Comprueba tu conexión e inténtalo de nuevo.');
    }
  }

  void _message(String message) => showDialog<void>(context: context, builder: (_) => AlertDialog(content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Entendido'))]));
}

class SongDetail extends StatelessWidget {
  final Song song;
  const SongDetail({super.key, required this.song});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Canción')),
    body: Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(song.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Color(0xFF14233B))),
      const SizedBox(height: 7), Text(song.artist, style: const TextStyle(color: Color(0xFF77869A))),
      const SizedBox(height: 22), Chip(label: Text('Tonalidad: ${song.key}')),
      const SizedBox(height: 18),
      Container(width: double.infinity, padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Letra y acordes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        SizedBox(height: 10), Text('El contenido se añadirá al catálogo cuando esté verificado y autorizado para su publicación.', style: TextStyle(color: Color(0xFF77869A), height: 1.5)),
      ])),
    ])),
  );
}
