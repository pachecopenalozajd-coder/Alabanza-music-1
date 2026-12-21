import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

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
        title: 'STRA',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF080808),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFFD8D8D8),
            secondary: Color(0xFF9B9B9B),
            surface: Color(0xFF151515),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF080808),
            foregroundColor: Color(0xFFF2F2F2),
            elevation: 0,
          ),
          cardTheme: const CardThemeData(
            color: Color(0xFF171717),
            elevation: 0,
          ),
        ),
        home: const MainScreen(),
      );
}

class Song {
  final String id;
  final String title;
  final String artist;
  final String key;
  final String category;
  final String lyrics;
  final String chords;
  final String sourceUrl;

  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.key,
    required this.category,
    required this.lyrics,
    required this.chords,
    required this.sourceUrl,
  });

  factory Song.fromMap(Map<String, dynamic> row) => Song(
        id: row['id']?.toString() ?? '',
        title: row['title']?.toString() ?? 'Sin título',
        artist: row['artist']?.toString() ?? 'Artista desconocido',
        key: row['song_key']?.toString() ?? '—',
        category: row['category']?.toString() ?? 'Adoración',
        lyrics: row['lyrics']?.toString() ?? '',
        chords: row['chords']?.toString() ?? '',
        sourceUrl: row['source_url']?.toString() ?? '',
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
  List<Song> pendingSongs = [];
  List<Map<String, dynamic>> repertoires = [];
  bool isModerator = false;
  Set<String> favoriteIds = {};
  bool loadingSongs = true;
  bool loadingFavorites = false;
  String? songsError;
  StreamSubscription<AuthState>? authSubscription;

  final titleController = TextEditingController();
  final artistController = TextEditingController();
  final keyController = TextEditingController();
  final lyricsController = TextEditingController();
  final chordsController = TextEditingController();
  final sourceController = TextEditingController();
  final categoryController = TextEditingController(text: 'Adoración');

  User? get currentUser {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    try {
      authSubscription =
          Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (!mounted) return;
        setState(() {});
        _loadFavorites();
        _loadSongs();
        _loadAccountData();
      });
    } catch (error) {
      // Allows the UI to render in isolated widget tests without Supabase.
      debugPrint('Supabase todavía no está inicializado: $error');
    }
    _loadSongs();
    _loadFavorites();
    _loadAccountData();
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    titleController.dispose();
    artistController.dispose();
    keyController.dispose();
    lyricsController.dispose();
    chordsController.dispose();
    sourceController.dispose();
    categoryController.dispose();
    super.dispose();
  }

  Future<void> _loadSongs() async {
    if (!mounted) return;
    if (currentUser == null) {
      setState(() {
        catalogue = [];
        loadingSongs = false;
        songsError = null;
      });
      return;
    }
    setState(() {
      loadingSongs = true;
      songsError = null;
    });
    try {
      final rows = await Supabase.instance.client
          .from('songs')
          .select('id, title, artist, category, song_key, lyrics, chords, source_url')
          .eq('status', 'approved')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        catalogue = (rows as List)
            .map((row) => Song.fromMap(Map<String, dynamic>.from(row)))
            .toList();
        loadingSongs = false;
      });
    } catch (error, stack) {
      debugPrint('Error cargando catálogo: $error\n$stack');
      if (!mounted) return;
      setState(() {
        songsError = _friendlyError(error);
        loadingSongs = false;
      });
    }
  }

  Future<void> _loadFavorites() async {
    final user = currentUser;
    if (user == null) {
      if (mounted) setState(() => favoriteIds = {});
      return;
    }
    if (mounted) setState(() => loadingFavorites = true);
    try {
      final rows = await Supabase.instance.client
          .from('favorites')
          .select('song_id')
          .eq('user_id', user.id);
      if (!mounted) return;
      setState(() {
        favoriteIds = rows
            .map<String>((row) => row['song_id'].toString())
            .toSet();
        loadingFavorites = false;
      });
    } catch (error) {
      debugPrint('Error cargando favoritos: $error');
      if (mounted) setState(() => loadingFavorites = false);
    }
  }

  Future<void> _loadAccountData() async {
    final user = currentUser;
    if (user == null) {
      if (mounted) setState(() {
        isModerator = false;
        repertoires = [];
        pendingSongs = [];
      });
      return;
    }
    try {
      final profile = await Supabase.instance.client.from('profiles')
          .select('role').eq('id', user.id).maybeSingle();
      final own = await Supabase.instance.client.from('repertoires')
          .select('id, name, description, created_at')
          .eq('user_id', user.id).order('created_at', ascending: false);
      final moderator = profile?['role'] == 'admin' || profile?['role'] == 'moderator';
      List<Song> pending = [];
      if (moderator) {
        final rows = await Supabase.instance.client.from('songs')
            .select('id, title, artist, category, song_key, lyrics, chords')
            .eq('status', 'pending').order('created_at');
        pending = (rows as List).map((row) =>
            Song.fromMap(Map<String, dynamic>.from(row))).toList();
      }
      if (!mounted) return;
      setState(() {
        isModerator = moderator;
        repertoires = List<Map<String, dynamic>>.from(own);
        pendingSongs = pending;
      });
    } catch (error) {
      debugPrint('Error cargando perfil y repertorios: $error');
    }
  }

  Future<void> _createRepertoire() async {
    if (currentUser == null) {
      _showMessage('Inicia sesión para crear repertorios.');
      return;
    }
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo repertorio'),
        content: TextField(controller: controller, autofocus: true, maxLength: 100,
          decoration: const InputDecoration(hintText: 'Ej. Domingo por la mañana')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () {
            if (controller.text.trim().isNotEmpty) {
              Navigator.pop(ctx, controller.text.trim());
            }
          }, child: const Text('Crear')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    try {
      await Supabase.instance.client.from('repertoires').insert({
        'user_id': currentUser!.id,
        'name': name,
      });
      await _loadAccountData();
      _showMessage('Repertorio creado.');
    } catch (error) {
      _showMessage('No se pudo crear el repertorio: ' + _friendlyError(error));
    }
  }

  Future<void> _addSongToRepertoire(Song song) async {
    await _loadAccountData();
    if (!mounted) return;
    if (repertoires.isEmpty) {
      _showMessage('Crea primero un repertorio desde tu perfil.');
      return;
    }
    final selected = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Añadir a repertorio'),
        children: repertoires.map((r) => SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, r),
          child: Text(r['name']?.toString() ?? 'Repertorio'),
        )).toList(),
      ),
    );
    if (selected == null) return;
    try {
      await Supabase.instance.client.from('repertoire_songs').upsert({
        'repertoire_id': selected['id'],
        'song_id': song.id,
      });
      _showMessage('Canción añadida al repertorio.');
    } catch (error) {
      _showMessage('No se pudo añadir: ' + _friendlyError(error));
    }
  }

  bool _hasIntegratedChordSheet(String value) {
    final chordPattern = RegExp(
      r'\[[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/[A-G](?:#|b)?)?\]',
    );
    if (!chordPattern.hasMatch(value)) return false;
    final lyricText = value
        .replaceAll(chordPattern, '')
        .replaceAll(
          RegExp(
            r'^\s*(?:INTRO|VERSE|CHORUS|BRIDGE|OUTRO|PUENTE|CORO|ESTROFA)(?:\s+[0-9]+)?\s*$',
            multiLine: true,
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    return RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}').hasMatch(lyricText);
  }

  Future<void> _reviewSong(Song song, bool approve) async {
    if (approve && !_hasIntegratedChordSheet(song.chords)) {
      _showMessage(
        'No se puede aprobar: falta una hoja completa con letra y acordes integrados verificados.',
      );
      return;
    }
    try {
      await Supabase.instance.client.from('songs').update({
        'status': approve ? 'approved' : 'rejected',
        'reviewed_by': currentUser!.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', song.id);
      await _loadAccountData();
      await _loadSongs();
      _showMessage(approve ? 'Canción aprobada y publicada.' : 'Canción rechazada.');
    } catch (error) {
      _showMessage('No se pudo revisar: ' + _friendlyError(error));
    }
  }

  Future<bool> _toggleFavorite(Song song) async {
    final user = currentUser;
    if (user == null) {
      _showMessage('Inicia sesión para guardar canciones favoritas.');
      return false;
    }
    final wasFavorite = favoriteIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteIds.remove(song.id);
      } else {
        favoriteIds.add(song.id);
      }
    });
    try {
      if (wasFavorite) {
        await Supabase.instance.client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('song_id', song.id);
      } else {
        await Supabase.instance.client.from('favorites').insert({
          'user_id': user.id,
          'song_id': song.id,
        });
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        if (wasFavorite) {
          favoriteIds.add(song.id);
        } else {
          favoriteIds.remove(song.id);
        }
      });
      _showMessage('No se pudo actualizar el favorito: ${_friendlyError(error)}');
      return false;
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('SocketException') ||
        value.contains('Failed host lookup') ||
        value.contains('Network is unreachable')) {
      return 'Error de red (diagnóstico): $value';
    }
    if (value.contains('relation') && value.contains('does not exist')) {
      return 'Falta configurar la base de datos de STRA en Supabase.';
    }
    if (value.contains('permission denied') ||
        value.contains('row-level security') ||
        value.contains('RLS')) {
      return 'Supabase ha bloqueado esta operación por sus permisos de seguridad.';
    }
    if (value.contains('Invalid login credentials')) {
      return 'El correo o la contraseña no son correctos.';
    }
    if (value.contains('Email not confirmed')) {
      return 'Confirma tu correo electrónico antes de iniciar sesión.';
    }
    return value.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final Widget page = switch (tab) {
      0 => _home(),
      1 => _search(),
      2 => _contribute(),
      _ => _profile(),
    };

    // La aplicación es una biblioteca privada: sin sesión solo se muestra el acceso.
    if (currentUser == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                  ),
                  const SizedBox(height: 22),
                  const Text('STRA',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text('Tu biblioteca privada de canciones, acordes y repertorios.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFAAAAAA), height: 1.5)),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _showAuthDialog,
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Entrar a mi biblioteca'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Aportar',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget _home() => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFF202020),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('STRA',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                  fontSize: 17,
                                  color: Color(0xFFF2F2F2))),
                          Text('',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 3,
                                  fontSize: 10,
                                  color: Color(0xFFAAAAAA))),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => setState(() => tab = 3),
                        icon: const Icon(Icons.account_circle_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Text('La música que une\na la iglesia.',
                      style: TextStyle(
                          fontSize: 30,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text(
                    'Encuentra canciones, tonos y recursos para tu próximo tiempo de alabanza.',
                    style: TextStyle(
                        color: Color(0xFFAAAAAA), height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  InkWell(
                    onTap: () => setState(() => tab = 1),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                          color: const Color(0xFF171717),
                          borderRadius: BorderRadius.circular(16)),
                      child: const Row(
                        children: [
                          Icon(Icons.search, color: Color(0xFFAAAAAA)),
                          SizedBox(width: 10),
                          Text('Buscar canciones o artistas...',
                              style: TextStyle(color: Color(0xFF888888))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(21),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        Color(0xFF303030),
                        Color(0xFF111111)
                      ]),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA TU EQUIPO DE STRA',
                            style: TextStyle(
                                color: Color(0xFFCFDDF0),
                                fontSize: 10,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 10),
                        Text('Prepara el repertorio\ncon propósito.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 12),
                        Text('Canciones · Tonos · Acordes',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Text('Canciones aprobadas',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFFF2F2F2))),
                      const Spacer(),
                      TextButton(
                          onPressed: _loadSongs,
                          child: const Text('Actualizar')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _catalogueStatus(),
            ),
          ),
          if (!loadingSongs && songsError == null && catalogue.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _songTile(catalogue[index]),
                  childCount: catalogue.length > 10 ? 10 : catalogue.length,
                ),
              ),
            ),
        ],
      );

  Widget _catalogueStatus() {
    if (loadingSongs) {
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()));
    }
    if (songsError != null) {
      return Column(children: [
        Text(songsError!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: _loadSongs, child: const Text('Reintentar')),
      ]);
    }
    if (catalogue.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
            'Todavía no hay canciones aprobadas. ¡Puedes ser de los primeros en aportar!'),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _search() {
    final found = catalogue
        .where((song) =>
            '${song.title} ${song.artist} ${song.category}'
                .toLowerCase()
                .contains(query.toLowerCase()))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Explorar canciones',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text('Busca por título, artista o categoría.',
              style: TextStyle(color: Color(0xFFAAAAAA))),
          const SizedBox(height: 18),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              hintText: '¿Qué canción buscas?',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF171717),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: loadingSongs
                ? const Center(child: CircularProgressIndicator())
                : songsError != null
                    ? Center(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            Text(songsError!),
                            TextButton(
                                onPressed: _loadSongs,
                                child: const Text('Reintentar')),
                          ]))
                    : found.isEmpty
                        ? const Center(
                            child: Text(
                                'No hay canciones aprobadas que coincidan.'))
                        : ListView(
                            children: found.map(_songTile).toList()),
          ),
        ],
      ),
    );
  }

  Widget _songTile(Song song) => Card(
        color: const Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Color(0xFF292929), width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF343434), Color(0xFF1D1D1D)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF454545)),
            ),
            child: const Icon(Icons.music_note_rounded,
                color: Color(0xFFE0E0E0), size: 25),
          ),
          title: Text(
            song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFF5F5F5),
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${song.artist}  ·  ${song.category}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12),
            ),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF292929),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF505050)),
            ),
            child: Text(
              song.key.trim().isEmpty ? '—' : song.key,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SongDetail(
                song: song,
                isFavorite: favoriteIds.contains(song.id),
                onToggleFavorite: () => _toggleFavorite(song),
                onAddToRepertoire: () => _addSongToRepertoire(song),
              ),
            ),
          ),
        ),
      );

  Widget _contribute() => ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Text('Aporta una canción',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text(
              'Comparte la letra con los acordes colocados encima de cada frase. Cada propuesta será revisada antes de publicarse.',
              style: TextStyle(
                  color: Color(0xFFAAAAAA), height: 1.45)),
          const SizedBox(height: 22),
          _field(titleController, 'Título de la canción'),
          const SizedBox(height: 12),
          _field(artistController, 'Artista o ministerio'),
          const SizedBox(height: 12),
          _field(categoryController, 'Categoría (ej. Adoración, Alabanza, Himnos)'),
          const SizedBox(height: 12),
          _field(keyController, 'Tonalidad (opcional)'),
          const SizedBox(height: 12),
          _field(chordsController, 'Letra + acordes (pon los acordes encima de cada frase)', lines: 14),
          const SizedBox(height: 12),
          _field(sourceController, 'Enlace de referencia (opcional)'),
          const SizedBox(height: 18),
          FilledButton.icon(
              onPressed: _submitSong,
              icon: const Icon(Icons.send),
              label: const Text('Enviar para revisión')),
          const SizedBox(height: 10),
          const Center(
              child: Text('Publicación sujeta a moderación',
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF8A97A8)))),
        ],
      );

  Widget _field(TextEditingController controller, String hint,
          {int lines = 1}) =>
      TextField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: const Color(0xFF171717),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none),
        ),
      );

  Widget _profile() {
    final user = currentUser;
    final favorites =
        catalogue.where((song) => favoriteIds.contains(song.id)).toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Tu espacio',
            style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF2F2F2))),
        const SizedBox(height: 18),
        const CircleAvatar(
            radius: 34,
            backgroundColor: Color(0xFF202020),
            child: Icon(Icons.person,
                size: 36, color: Color(0xFFC7C7C7))),
        const SizedBox(height: 14),
        Text(
            user == null
                ? 'Bienvenido a STRA'
                : user.email ?? 'Cuenta conectada',
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          user == null
              ? 'Inicia sesión para guardar favoritos y enviar canciones.'
              : 'Tu cuenta ya puede guardar favoritos y enviar canciones.',
          style: const TextStyle(
              color: Color(0xFFAAAAAA), height: 1.5),
        ),
        const SizedBox(height: 22),
        if (user == null)
          FilledButton.icon(
              onPressed: _showAuthDialog,
              icon: const Icon(Icons.login),
              label: const Text('Iniciar sesión'))
        else
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (error) {
                _showMessage(_friendlyError(error));
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        const SizedBox(height: 24),
        Row(children: [
          const Text('Tus canciones favoritas',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
              onPressed: _loadFavorites,
              icon: const Icon(Icons.refresh)),
        ]),
        if (loadingFavorites)
          const Center(child: CircularProgressIndicator())
        else if (user == null)
          const Text('Inicia sesión para consultar tus favoritos.')
        else if (favorites.isEmpty)
          const Text('Aún no has guardado canciones.')
        else
          ...favorites.map(_songTile),
        const SizedBox(height: 24),
        Row(children: [
          const Expanded(child: Text('Mis repertorios',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _createRepertoire, icon: const Icon(Icons.add_circle_outline)),
        ]),
        if (repertoires.isEmpty)
          const Text('Todavía no has creado repertorios.')
        else
          ...repertoires.map((r) => Card(
            color: const Color(0xFF171717), elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.queue_music, color: Color(0xFFC7C7C7)),
              title: Text(r['name']?.toString() ?? ''),
              subtitle: Text(r['description']?.toString() ?? 'Tu lista personal de canciones'),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RepertoireDetail(
                  repertoireId: r['id'].toString(),
                  repertoireName: r['name']?.toString() ?? 'Repertorio',
                ),
              )),
              trailing: IconButton(
                tooltip: 'Eliminar repertorio',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar repertorio'),
                      content: const Text('Se eliminará este repertorio y su lista de canciones.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
                      ],
                    ),
                  );
                  if (yes == true) {
                    try {
                      await Supabase.instance.client.from('repertoires')
                          .delete().eq('id', r['id']);
                      await _loadAccountData();
                    } catch (error) {
                      _showMessage('No se pudo eliminar: ' + _friendlyError(error));
                    }
                  }
                },
              ),
            ),
          )),
        if (isModerator) ...[
          const SizedBox(height: 24),
          Row(children: [
            const Expanded(child: Text('Panel de moderación',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            Text(pendingSongs.length.toString() + ' pendientes'),
            IconButton(onPressed: _loadAccountData, icon: const Icon(Icons.refresh)),
          ]),
          if (pendingSongs.isEmpty)
            const Text('No hay canciones pendientes de revisión.')
          else
            ...pendingSongs.map((song) => Card(
              color: const Color(0xFF171717), elevation: 0,
              child: ListTile(
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.category),
                trailing: Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'Rechazar', onPressed: () => _reviewSong(song, false),
                      icon: const Icon(Icons.close, color: Colors.red)),
                  IconButton(tooltip: 'Aprobar', onPressed: () => _reviewSong(song, true),
                      icon: const Icon(Icons.check_circle, color: Colors.green)),
                ]),
              ),
            )),
        ],
      ],
    );
  }

  Future<void> _showAuthDialog() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    var busy = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Tu cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico'),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Contraseña'),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(errorText!,
                    style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validEmail(email)) {
                  setDialogState(() => errorText = 'Introduce un correo electrónico válido.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.resetPasswordForEmail(email);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _showMessage('Si el correo está registrado, recibirás instrucciones para recuperar la contraseña.');
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Recuperar contraseña'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validCredentials(email, passwordController.text)) {
                  setDialogState(() => errorText =
                      'Introduce un correo válido y una contraseña de al menos 6 caracteres.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.signInWithPassword(
                    email: email,
                    password: passwordController.text,
                  );
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Iniciar sesión'),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    passwordController.dispose();
  }

  bool _validEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  bool _validCredentials(String email, String password) =>
      _validEmail(email) && password.length >= 6;

  Future<void> _submitSong() async {
    if (titleController.text.trim().isEmpty) {
      _showMessage('Escribe al menos el título de la canción.');
      return;
    }
    final user = currentUser;
    if (user == null) {
      setState(() => tab = 3);
      _showMessage(
          'Inicia sesión desde tu perfil para continuar.');
      return;
    }
    try {
      await Supabase.instance.client.from('songs').insert({
        'title': titleController.text.trim(),
        'category': categoryController.text.trim().isEmpty ? 'Adoración' : categoryController.text.trim(),
        'artist': artistController.text.trim().isEmpty
            ? null
            : artistController.text.trim(),
        'song_key':
            keyController.text.trim().isEmpty ? null : keyController.text.trim(),
        // Formato unificado: acordes y letra juntos, tal como se muestran
        // en el cancionero. Se conserva el espaciado y los saltos de línea.
        'lyrics': null,
        'chords': chordsController.text.trim().isEmpty
            ? null
            : chordsController.text.trim(),
        'source_url': sourceController.text.trim().isEmpty
            ? null
            : sourceController.text.trim(),
        'submitted_by': user.id,
        'status': 'pending',
      });
      titleController.clear();
      artistController.clear();
      keyController.clear();
      lyricsController.clear();
      chordsController.clear();
      sourceController.clear();
      categoryController.text = 'Adoración';
      if (mounted) {
        _showMessage(
            '¡Canción enviada! Quedará pendiente hasta que sea revisada.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('No se pudo enviar: ${_friendlyError(error)}');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class SongDetail extends StatefulWidget {
  final Song song;
  final bool isFavorite;
  final Future<bool> Function() onToggleFavorite;
  final VoidCallback onAddToRepertoire;

  const SongDetail({
    super.key,
    required this.song,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToRepertoire,
  });

  @override
  State<SongDetail> createState() => _SongDetailState();
}

class _SongDetailState extends State<SongDetail> {
  late bool isFavorite;
  bool updatingFavorite = false;
  bool liveMode = false;
  int transpose = 0;

  static const List<String> _sharpNotes = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  static const Map<String, int> _noteValues = {
    'C': 0, 'B#': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3,
    'E': 4, 'Fb': 4, 'F': 5, 'E#': 5, 'F#': 6, 'Gb': 6, 'G': 7,
    'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11, 'Cb': 11,
  };

  @override
  void initState() {
    super.initState();
    isFavorite = widget.isFavorite;
  }

  String _transposeNote(String note, int amount) {
    final value = _noteValues[note];
    if (value == null) return note;
    return _sharpNotes[(value + amount % 12 + 12) % 12];
  }

  String _transposeChordSheet(String source) {
    if (transpose == 0) return source;
    final chordRoot = RegExp(
      r'(?<![A-Za-z])([A-G])([#b]?)(?=(?:m|maj|min|dim|aug|sus|add|6|7|9|11|13|\+|°|/|\b))',
    );
    return source.replaceAllMapped(chordRoot, (match) {
      final original = '${match.group(1)}${match.group(2) ?? ''}';
      return _transposeNote(original, transpose);
    });
  }

  String _displayKey(String source) {
    if (source.trim().isEmpty || source == '—' || transpose == 0) {
      return source.isEmpty ? '—' : source;
    }
    final match = RegExp(r'^([A-G])([#b]?)(.*)$').firstMatch(source.trim());
    if (match == null) return source;
    final root = '${match.group(1)}${match.group(2) ?? ''}';
    return '${_transposeNote(root, transpose)}${match.group(3) ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final background = const Color(0xFF080808);
    final foreground = Colors.white;
    final muted = Colors.white70;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: const Color(0xFF080808),
        foregroundColor: Colors.white,
        title: Text(liveMode ? 'Modo directo' : 'Canción'),
        actions: [
          IconButton(
            tooltip: liveMode ? 'Salir del modo directo' : 'Modo directo',
            onPressed: () => setState(() => liveMode = !liveMode),
            icon: Icon(liveMode ? Icons.visibility_off : Icons.visibility),
          ),
          IconButton(tooltip: 'Añadir a repertorio', onPressed: widget.onAddToRepertoire, icon: const Icon(Icons.playlist_add)),
          IconButton(
            tooltip: isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
            onPressed: updatingFavorite ? null : () async {
              setState(() => updatingFavorite = true);
              final saved = await widget.onToggleFavorite();
              if (!mounted) return;
              setState(() { if (saved) isFavorite = !isFavorite; updatingFavorite = false; });
            },
            icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(liveMode ? 18 : 22),
        children: [
          Text(song.title, style: TextStyle(fontSize: liveMode ? 32 : 28, height: 1.12, fontWeight: FontWeight.w800, color: foreground)),
          const SizedBox(height: 7),
          Text(song.artist, style: TextStyle(color: muted, fontSize: liveMode ? 18 : 14)),
          const SizedBox(height: 12),
          if (song.sourceUrl.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(song.sourceUrl);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Consultar fuente de acordes'),
            )),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('Tonalidad: ${_displayKey(song.key)}')),
            Chip(label: Text(song.category)),
            if (transpose != 0) Chip(label: Text('${transpose > 0 ? '+' : ''}${transpose} semitonos')),
          ]),
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFF171717),
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Transponer tono', style: TextStyle(color: foreground, fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'Bajar un semitono', onPressed: () => setState(() => transpose--), icon: Icon(Icons.remove_circle_outline, color: foreground)),
                Text('${transpose > 0 ? '+' : ''}${transpose}', style: TextStyle(color: foreground, fontWeight: FontWeight.bold)),
                IconButton(tooltip: 'Subir un semitono', onPressed: () => setState(() => transpose++), icon: Icon(Icons.add_circle_outline, color: foreground)),
                TextButton(onPressed: transpose == 0 ? null : () => setState(() => transpose = 0), child: const Text('Reset')),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (song.chords.trim().isNotEmpty)
            _contentCard('Letra y acordes', _transposeChordSheet(song.chords), liveMode, foreground),
          // Compatibilidad con canciones antiguas que guardaban la letra
          // y los acordes en campos separados.
          if (song.lyrics.trim().isNotEmpty && song.chords.trim().isEmpty)
            _contentCard('Letra', song.lyrics, liveMode, foreground),
          if (song.lyrics.trim().isEmpty && song.chords.trim().isEmpty)
            Container(
              width: double.infinity, padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(18)),
              child: Text('Esta canción todavía no tiene letra ni acordes publicados.', style: TextStyle(color: muted, height: 1.5)),
            ),
        ],
      ),
    );
  }

  bool _isChordOnlyLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;
    final tokens = trimmed.split(RegExp(r'\s+'));
    final chordToken = RegExp(
      r'^[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/(?:[A-G](?:#|b)?))?',
    );
    return tokens.every((token) {
      final match = chordToken.matchAsPrefix(token);
      return match != null && match.end == token.length;
    });
  }

  TextSpan _formattedChordSheet(String body, TextStyle baseStyle) {
    final normalizedBody = body.replaceAll(r'\\n', '\n').replaceAll(r'\n', '\n');
    final lines = normalizedBody.split('\n');
    final spans = <TextSpan>[];
    final chordStyle = baseStyle.copyWith(
      color: const Color(0xFF69AFFF),
      fontWeight: FontWeight.w700,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_isChordOnlyLine(line)) {
        spans.add(TextSpan(text: line, style: chordStyle));
      } else {
        final intro = RegExp(r'^(\s*Intro:\s*)(.*)', caseSensitive: false)
            .firstMatch(line);
        if (intro != null && intro.group(2)!.trim().isNotEmpty) {
          spans.add(TextSpan(text: intro.group(1), style: baseStyle));
          spans.add(TextSpan(text: intro.group(2), style: chordStyle));
        } else {
          final inlineChord = RegExp(
            r'\[([A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/[A-G](?:#|b)?)?)\]',
          );
          var cursor = 0;
          for (final match in inlineChord.allMatches(line)) {
            if (match.start > cursor) {
              spans.add(TextSpan(text: line.substring(cursor, match.start), style: baseStyle));
            }
            spans.add(TextSpan(text: match.group(1), style: chordStyle));
            cursor = match.end;
          }
          if (cursor < line.length) {
            spans.add(TextSpan(text: line.substring(cursor), style: baseStyle));
          }
        }
      }
      if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  Widget _contentCard(String heading, String body, bool dark, Color foreground) {
    final textStyle = TextStyle(
      color: foreground,
      height: dark ? 1.85 : 1.6,
      fontSize: dark ? (heading == 'Letra y acordes' ? 16 : 21) : 15,
      fontFamily: (heading == 'Acordes' || heading == 'Letra y acordes')
          ? 'monospace'
          : null,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              color: foreground,
              fontWeight: FontWeight.bold,
              fontSize: dark ? 20 : 17,
            ),
          ),
          const SizedBox(height: 12),
          if (heading == 'Letra y acordes')
            SelectableText.rich(_formattedChordSheet(body, textStyle))
          else
            SelectableText(body, style: textStyle),
        ],
      ),
    );
  }
}
class RepertoireDetail extends StatefulWidget {
  final String repertoireId;
  final String repertoireName;

  const RepertoireDetail({
    super.key,
    required this.repertoireId,
    required this.repertoireName,
  });

  @override
  State<RepertoireDetail> createState() => _RepertoireDetailState();
}

class _RepertoireDetailState extends State<RepertoireDetail> {
  late Future<List<Map<String, dynamic>>> entries;

  @override
  void initState() {
    super.initState();
    entries = _loadEntries();
  }

  Future<List<Map<String, dynamic>>> _loadEntries() async {
    final rows = await Supabase.instance.client.from('repertoire_songs')
        .select('song_id, songs(id, title, artist, category, song_key, lyrics, chords, source_url)')
        .eq('repertoire_id', widget.repertoireId)
        .order('position');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _remove(String songId) async {
    try {
      await Supabase.instance.client.from('repertoire_songs')
          .delete().eq('repertoire_id', widget.repertoireId)
          .eq('song_id', songId);
      setState(() => entries = _loadEntries());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo quitar la canción: ' + error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.repertoireName)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('No se pudo cargar: ' + snapshot.error.toString()));
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return const Center(child: Text('Este repertorio todavía está vacío.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final song = row['songs'] == null
                ? null
                : Song.fromMap(Map<String, dynamic>.from(row['songs']));
            if (song == null) return const SizedBox.shrink();
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.key),
                trailing: IconButton(
                  tooltip: 'Quitar del repertorio',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _remove(song.id),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

), '')
        .trim();
    return RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}').hasMatch(lyricText);
  }

  Future<void> _reviewSong(Song song, bool approve) async {
    if (approve && !_hasIntegratedChordSheet(song.chords)) {
      _showMessage(
        'No se puede aprobar: falta una hoja completa con letra y acordes integrados verificados.',
      );
      return;
    }
    try {
      await Supabase.instance.client.from('songs').update({
        'status': approve ? 'approved' : 'rejected',
        'reviewed_by': currentUser!.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', song.id);
      await _loadAccountData();
      await _loadSongs();
      _showMessage(approve ? 'Canción aprobada y publicada.' : 'Canción rechazada.');
    } catch (error) {
      _showMessage('No se pudo revisar: ' + _friendlyError(error));
    }
  }

  Future<bool> _toggleFavorite(Song song) async {
    final user = currentUser;
    if (user == null) {
      _showMessage('Inicia sesión para guardar canciones favoritas.');
      return false;
    }
    final wasFavorite = favoriteIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteIds.remove(song.id);
      } else {
        favoriteIds.add(song.id);
      }
    });
    try {
      if (wasFavorite) {
        await Supabase.instance.client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('song_id', song.id);
      } else {
        await Supabase.instance.client.from('favorites').insert({
          'user_id': user.id,
          'song_id': song.id,
        });
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        if (wasFavorite) {
          favoriteIds.add(song.id);
        } else {
          favoriteIds.remove(song.id);
        }
      });
      _showMessage('No se pudo actualizar el favorito: ${_friendlyError(error)}');
      return false;
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('SocketException') ||
        value.contains('Failed host lookup') ||
        value.contains('Network is unreachable')) {
      return 'Error de red (diagnóstico): $value';
    }
    if (value.contains('relation') && value.contains('does not exist')) {
      return 'Falta configurar la base de datos de STRA en Supabase.';
    }
    if (value.contains('permission denied') ||
        value.contains('row-level security') ||
        value.contains('RLS')) {
      return 'Supabase ha bloqueado esta operación por sus permisos de seguridad.';
    }
    if (value.contains('Invalid login credentials')) {
      return 'El correo o la contraseña no son correctos.';
    }
    if (value.contains('Email not confirmed')) {
      return 'Confirma tu correo electrónico antes de iniciar sesión.';
    }
    return value.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final Widget page = switch (tab) {
      0 => _home(),
      1 => _search(),
      2 => _contribute(),
      _ => _profile(),
    };

    // La aplicación es una biblioteca privada: sin sesión solo se muestra el acceso.
    if (currentUser == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                  ),
                  const SizedBox(height: 22),
                  const Text('STRA',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text('Tu biblioteca privada de canciones, acordes y repertorios.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFAAAAAA), height: 1.5)),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _showAuthDialog,
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Entrar a mi biblioteca'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Aportar',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget _home() => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFF202020),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('STRA',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                  fontSize: 17,
                                  color: Color(0xFFF2F2F2))),
                          Text('',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 3,
                                  fontSize: 10,
                                  color: Color(0xFFAAAAAA))),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => setState(() => tab = 3),
                        icon: const Icon(Icons.account_circle_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Text('La música que une\na la iglesia.',
                      style: TextStyle(
                          fontSize: 30,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text(
                    'Encuentra canciones, tonos y recursos para tu próximo tiempo de alabanza.',
                    style: TextStyle(
                        color: Color(0xFFAAAAAA), height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  InkWell(
                    onTap: () => setState(() => tab = 1),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                          color: const Color(0xFF171717),
                          borderRadius: BorderRadius.circular(16)),
                      child: const Row(
                        children: [
                          Icon(Icons.search, color: Color(0xFFAAAAAA)),
                          SizedBox(width: 10),
                          Text('Buscar canciones o artistas...',
                              style: TextStyle(color: Color(0xFF888888))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(21),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        Color(0xFF303030),
                        Color(0xFF111111)
                      ]),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA TU EQUIPO DE STRA',
                            style: TextStyle(
                                color: Color(0xFFCFDDF0),
                                fontSize: 10,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 10),
                        Text('Prepara el repertorio\ncon propósito.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 12),
                        Text('Canciones · Tonos · Acordes',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Text('Canciones aprobadas',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFFF2F2F2))),
                      const Spacer(),
                      TextButton(
                          onPressed: _loadSongs,
                          child: const Text('Actualizar')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _catalogueStatus(),
            ),
          ),
          if (!loadingSongs && songsError == null && catalogue.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _songTile(catalogue[index]),
                  childCount: catalogue.length > 10 ? 10 : catalogue.length,
                ),
              ),
            ),
        ],
      );

  Widget _catalogueStatus() {
    if (loadingSongs) {
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()));
    }
    if (songsError != null) {
      return Column(children: [
        Text(songsError!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: _loadSongs, child: const Text('Reintentar')),
      ]);
    }
    if (catalogue.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
            'Todavía no hay canciones aprobadas. ¡Puedes ser de los primeros en aportar!'),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _search() {
    final found = catalogue
        .where((song) =>
            '${song.title} ${song.artist} ${song.category}'
                .toLowerCase()
                .contains(query.toLowerCase()))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Explorar canciones',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text('Busca por título, artista o categoría.',
              style: TextStyle(color: Color(0xFFAAAAAA))),
          const SizedBox(height: 18),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              hintText: '¿Qué canción buscas?',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF171717),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: loadingSongs
                ? const Center(child: CircularProgressIndicator())
                : songsError != null
                    ? Center(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            Text(songsError!),
                            TextButton(
                                onPressed: _loadSongs,
                                child: const Text('Reintentar')),
                          ]))
                    : found.isEmpty
                        ? const Center(
                            child: Text(
                                'No hay canciones aprobadas que coincidan.'))
                        : ListView(
                            children: found.map(_songTile).toList()),
          ),
        ],
      ),
    );
  }

  Widget _songTile(Song song) => Card(
        color: const Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Color(0xFF292929), width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF343434), Color(0xFF1D1D1D)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF454545)),
            ),
            child: const Icon(Icons.music_note_rounded,
                color: Color(0xFFE0E0E0), size: 25),
          ),
          title: Text(
            song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFF5F5F5),
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${song.artist}  ·  ${song.category}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12),
            ),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF292929),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF505050)),
            ),
            child: Text(
              song.key.trim().isEmpty ? '—' : song.key,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SongDetail(
                song: song,
                isFavorite: favoriteIds.contains(song.id),
                onToggleFavorite: () => _toggleFavorite(song),
                onAddToRepertoire: () => _addSongToRepertoire(song),
              ),
            ),
          ),
        ),
      );

  Widget _contribute() => ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Text('Aporta una canción',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text(
              'Comparte la letra con los acordes colocados encima de cada frase. Cada propuesta será revisada antes de publicarse.',
              style: TextStyle(
                  color: Color(0xFFAAAAAA), height: 1.45)),
          const SizedBox(height: 22),
          _field(titleController, 'Título de la canción'),
          const SizedBox(height: 12),
          _field(artistController, 'Artista o ministerio'),
          const SizedBox(height: 12),
          _field(categoryController, 'Categoría (ej. Adoración, Alabanza, Himnos)'),
          const SizedBox(height: 12),
          _field(keyController, 'Tonalidad (opcional)'),
          const SizedBox(height: 12),
          _field(chordsController, 'Letra + acordes (pon los acordes encima de cada frase)', lines: 14),
          const SizedBox(height: 12),
          _field(sourceController, 'Enlace de referencia (opcional)'),
          const SizedBox(height: 18),
          FilledButton.icon(
              onPressed: _submitSong,
              icon: const Icon(Icons.send),
              label: const Text('Enviar para revisión')),
          const SizedBox(height: 10),
          const Center(
              child: Text('Publicación sujeta a moderación',
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF8A97A8)))),
        ],
      );

  Widget _field(TextEditingController controller, String hint,
          {int lines = 1}) =>
      TextField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: const Color(0xFF171717),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none),
        ),
      );

  Widget _profile() {
    final user = currentUser;
    final favorites =
        catalogue.where((song) => favoriteIds.contains(song.id)).toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Tu espacio',
            style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF2F2F2))),
        const SizedBox(height: 18),
        const CircleAvatar(
            radius: 34,
            backgroundColor: Color(0xFF202020),
            child: Icon(Icons.person,
                size: 36, color: Color(0xFFC7C7C7))),
        const SizedBox(height: 14),
        Text(
            user == null
                ? 'Bienvenido a STRA'
                : user.email ?? 'Cuenta conectada',
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          user == null
              ? 'Inicia sesión para guardar favoritos y enviar canciones.'
              : 'Tu cuenta ya puede guardar favoritos y enviar canciones.',
          style: const TextStyle(
              color: Color(0xFFAAAAAA), height: 1.5),
        ),
        const SizedBox(height: 22),
        if (user == null)
          FilledButton.icon(
              onPressed: _showAuthDialog,
              icon: const Icon(Icons.login),
              label: const Text('Iniciar sesión'))
        else
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (error) {
                _showMessage(_friendlyError(error));
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        const SizedBox(height: 24),
        Row(children: [
          const Text('Tus canciones favoritas',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
              onPressed: _loadFavorites,
              icon: const Icon(Icons.refresh)),
        ]),
        if (loadingFavorites)
          const Center(child: CircularProgressIndicator())
        else if (user == null)
          const Text('Inicia sesión para consultar tus favoritos.')
        else if (favorites.isEmpty)
          const Text('Aún no has guardado canciones.')
        else
          ...favorites.map(_songTile),
        const SizedBox(height: 24),
        Row(children: [
          const Expanded(child: Text('Mis repertorios',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _createRepertoire, icon: const Icon(Icons.add_circle_outline)),
        ]),
        if (repertoires.isEmpty)
          const Text('Todavía no has creado repertorios.')
        else
          ...repertoires.map((r) => Card(
            color: const Color(0xFF171717), elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.queue_music, color: Color(0xFFC7C7C7)),
              title: Text(r['name']?.toString() ?? ''),
              subtitle: Text(r['description']?.toString() ?? 'Tu lista personal de canciones'),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RepertoireDetail(
                  repertoireId: r['id'].toString(),
                  repertoireName: r['name']?.toString() ?? 'Repertorio',
                ),
              )),
              trailing: IconButton(
                tooltip: 'Eliminar repertorio',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar repertorio'),
                      content: const Text('Se eliminará este repertorio y su lista de canciones.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
                      ],
                    ),
                  );
                  if (yes == true) {
                    try {
                      await Supabase.instance.client.from('repertoires')
                          .delete().eq('id', r['id']);
                      await _loadAccountData();
                    } catch (error) {
                      _showMessage('No se pudo eliminar: ' + _friendlyError(error));
                    }
                  }
                },
              ),
            ),
          )),
        if (isModerator) ...[
          const SizedBox(height: 24),
          Row(children: [
            const Expanded(child: Text('Panel de moderación',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            Text(pendingSongs.length.toString() + ' pendientes'),
            IconButton(onPressed: _loadAccountData, icon: const Icon(Icons.refresh)),
          ]),
          if (pendingSongs.isEmpty)
            const Text('No hay canciones pendientes de revisión.')
          else
            ...pendingSongs.map((song) => Card(
              color: const Color(0xFF171717), elevation: 0,
              child: ListTile(
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.category),
                trailing: Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'Rechazar', onPressed: () => _reviewSong(song, false),
                      icon: const Icon(Icons.close, color: Colors.red)),
                  IconButton(tooltip: 'Aprobar', onPressed: () => _reviewSong(song, true),
                      icon: const Icon(Icons.check_circle, color: Colors.green)),
                ]),
              ),
            )),
        ],
      ],
    );
  }

  Future<void> _showAuthDialog() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    var busy = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Tu cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico'),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Contraseña'),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(errorText!,
                    style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validEmail(email)) {
                  setDialogState(() => errorText = 'Introduce un correo electrónico válido.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.resetPasswordForEmail(email);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _showMessage('Si el correo está registrado, recibirás instrucciones para recuperar la contraseña.');
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Recuperar contraseña'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validCredentials(email, passwordController.text)) {
                  setDialogState(() => errorText =
                      'Introduce un correo válido y una contraseña de al menos 6 caracteres.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.signInWithPassword(
                    email: email,
                    password: passwordController.text,
                  );
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Iniciar sesión'),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    passwordController.dispose();
  }

  bool _validEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  bool _validCredentials(String email, String password) =>
      _validEmail(email) && password.length >= 6;

  Future<void> _submitSong() async {
    if (titleController.text.trim().isEmpty) {
      _showMessage('Escribe al menos el título de la canción.');
      return;
    }
    final user = currentUser;
    if (user == null) {
      setState(() => tab = 3);
      _showMessage(
          'Inicia sesión desde tu perfil para continuar.');
      return;
    }
    try {
      await Supabase.instance.client.from('songs').insert({
        'title': titleController.text.trim(),
        'category': categoryController.text.trim().isEmpty ? 'Adoración' : categoryController.text.trim(),
        'artist': artistController.text.trim().isEmpty
            ? null
            : artistController.text.trim(),
        'song_key':
            keyController.text.trim().isEmpty ? null : keyController.text.trim(),
        // Formato unificado: acordes y letra juntos, tal como se muestran
        // en el cancionero. Se conserva el espaciado y los saltos de línea.
        'lyrics': null,
        'chords': chordsController.text.trim().isEmpty
            ? null
            : chordsController.text.trim(),
        'source_url': sourceController.text.trim().isEmpty
            ? null
            : sourceController.text.trim(),
        'submitted_by': user.id,
        'status': 'pending',
      });
      titleController.clear();
      artistController.clear();
      keyController.clear();
      lyricsController.clear();
      chordsController.clear();
      sourceController.clear();
      categoryController.text = 'Adoración';
      if (mounted) {
        _showMessage(
            '¡Canción enviada! Quedará pendiente hasta que sea revisada.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('No se pudo enviar: ${_friendlyError(error)}');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class SongDetail extends StatefulWidget {
  final Song song;
  final bool isFavorite;
  final Future<bool> Function() onToggleFavorite;
  final VoidCallback onAddToRepertoire;

  const SongDetail({
    super.key,
    required this.song,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToRepertoire,
  });

  @override
  State<SongDetail> createState() => _SongDetailState();
}

class _SongDetailState extends State<SongDetail> {
  late bool isFavorite;
  bool updatingFavorite = false;
  bool liveMode = false;
  int transpose = 0;

  static const List<String> _sharpNotes = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  static const Map<String, int> _noteValues = {
    'C': 0, 'B#': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3,
    'E': 4, 'Fb': 4, 'F': 5, 'E#': 5, 'F#': 6, 'Gb': 6, 'G': 7,
    'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11, 'Cb': 11,
  };

  @override
  void initState() {
    super.initState();
    isFavorite = widget.isFavorite;
  }

  String _transposeNote(String note, int amount) {
    final value = _noteValues[note];
    if (value == null) return note;
    return _sharpNotes[(value + amount % 12 + 12) % 12];
  }

  String _transposeChordSheet(String source) {
    if (transpose == 0) return source;
    final chordRoot = RegExp(
      r'(?<![A-Za-z])([A-G])([#b]?)(?=(?:m|maj|min|dim|aug|sus|add|6|7|9|11|13|\+|°|/|\b))',
    );
    return source.replaceAllMapped(chordRoot, (match) {
      final original = '${match.group(1)}${match.group(2) ?? ''}';
      return _transposeNote(original, transpose);
    });
  }

  String _displayKey(String source) {
    if (source.trim().isEmpty || source == '—' || transpose == 0) {
      return source.isEmpty ? '—' : source;
    }
    final match = RegExp(r'^([A-G])([#b]?)(.*)$').firstMatch(source.trim());
    if (match == null) return source;
    final root = '${match.group(1)}${match.group(2) ?? ''}';
    return '${_transposeNote(root, transpose)}${match.group(3) ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final background = const Color(0xFF080808);
    final foreground = Colors.white;
    final muted = Colors.white70;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: const Color(0xFF080808),
        foregroundColor: Colors.white,
        title: Text(liveMode ? 'Modo directo' : 'Canción'),
        actions: [
          IconButton(
            tooltip: liveMode ? 'Salir del modo directo' : 'Modo directo',
            onPressed: () => setState(() => liveMode = !liveMode),
            icon: Icon(liveMode ? Icons.visibility_off : Icons.visibility),
          ),
          IconButton(tooltip: 'Añadir a repertorio', onPressed: widget.onAddToRepertoire, icon: const Icon(Icons.playlist_add)),
          IconButton(
            tooltip: isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
            onPressed: updatingFavorite ? null : () async {
              setState(() => updatingFavorite = true);
              final saved = await widget.onToggleFavorite();
              if (!mounted) return;
              setState(() { if (saved) isFavorite = !isFavorite; updatingFavorite = false; });
            },
            icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(liveMode ? 18 : 22),
        children: [
          Text(song.title, style: TextStyle(fontSize: liveMode ? 32 : 28, height: 1.12, fontWeight: FontWeight.w800, color: foreground)),
          const SizedBox(height: 7),
          Text(song.artist, style: TextStyle(color: muted, fontSize: liveMode ? 18 : 14)),
          const SizedBox(height: 12),
          if (song.sourceUrl.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(song.sourceUrl);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Consultar fuente de acordes'),
            )),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('Tonalidad: ${_displayKey(song.key)}')),
            Chip(label: Text(song.category)),
            if (transpose != 0) Chip(label: Text('${transpose > 0 ? '+' : ''}${transpose} semitonos')),
          ]),
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFF171717),
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Transponer tono', style: TextStyle(color: foreground, fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'Bajar un semitono', onPressed: () => setState(() => transpose--), icon: Icon(Icons.remove_circle_outline, color: foreground)),
                Text('${transpose > 0 ? '+' : ''}${transpose}', style: TextStyle(color: foreground, fontWeight: FontWeight.bold)),
                IconButton(tooltip: 'Subir un semitono', onPressed: () => setState(() => transpose++), icon: Icon(Icons.add_circle_outline, color: foreground)),
                TextButton(onPressed: transpose == 0 ? null : () => setState(() => transpose = 0), child: const Text('Reset')),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (song.chords.trim().isNotEmpty)
            _contentCard('Letra y acordes', _transposeChordSheet(song.chords), liveMode, foreground),
          // Compatibilidad con canciones antiguas que guardaban la letra
          // y los acordes en campos separados.
          if (song.lyrics.trim().isNotEmpty && song.chords.trim().isEmpty)
            _contentCard('Letra', song.lyrics, liveMode, foreground),
          if (song.lyrics.trim().isEmpty && song.chords.trim().isEmpty)
            Container(
              width: double.infinity, padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(18)),
              child: Text('Esta canción todavía no tiene letra ni acordes publicados.', style: TextStyle(color: muted, height: 1.5)),
            ),
        ],
      ),
    );
  }

  bool _isChordOnlyLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;
    final tokens = trimmed.split(RegExp(r'\s+'));
    final chordToken = RegExp(
      r'^[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/(?:[A-G](?:#|b)?))?',
    );
    return tokens.every((token) {
      final match = chordToken.matchAsPrefix(token);
      return match != null && match.end == token.length;
    });
  }

  TextSpan _formattedChordSheet(String body, TextStyle baseStyle) {
    final normalizedBody = body.replaceAll(r'\\n', '\n').replaceAll(r'\n', '\n');
    final lines = normalizedBody.split('\n');
    final spans = <TextSpan>[];
    final chordStyle = baseStyle.copyWith(
      color: const Color(0xFF69AFFF),
      fontWeight: FontWeight.w700,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_isChordOnlyLine(line)) {
        spans.add(TextSpan(text: line, style: chordStyle));
      } else {
        final intro = RegExp(r'^(\s*Intro:\s*)(.*)', caseSensitive: false)
            .firstMatch(line);
        if (intro != null && intro.group(2)!.trim().isNotEmpty) {
          spans.add(TextSpan(text: intro.group(1), style: baseStyle));
          spans.add(TextSpan(text: intro.group(2), style: chordStyle));
        } else {
          final inlineChord = RegExp(
            r'\[([A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/[A-G](?:#|b)?)?)\]',
          );
          var cursor = 0;
          for (final match in inlineChord.allMatches(line)) {
            if (match.start > cursor) {
              spans.add(TextSpan(text: line.substring(cursor, match.start), style: baseStyle));
            }
            spans.add(TextSpan(text: match.group(1), style: chordStyle));
            cursor = match.end;
          }
          if (cursor < line.length) {
            spans.add(TextSpan(text: line.substring(cursor), style: baseStyle));
          }
        }
      }
      if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  Widget _contentCard(String heading, String body, bool dark, Color foreground) {
    final textStyle = TextStyle(
      color: foreground,
      height: dark ? 1.85 : 1.6,
      fontSize: dark ? (heading == 'Letra y acordes' ? 16 : 21) : 15,
      fontFamily: (heading == 'Acordes' || heading == 'Letra y acordes')
          ? 'monospace'
          : null,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              color: foreground,
              fontWeight: FontWeight.bold,
              fontSize: dark ? 20 : 17,
            ),
          ),
          const SizedBox(height: 12),
          if (heading == 'Letra y acordes')
            SelectableText.rich(_formattedChordSheet(body, textStyle))
          else
            SelectableText(body, style: textStyle),
        ],
      ),
    );
  }
}
class RepertoireDetail extends StatefulWidget {
  final String repertoireId;
  final String repertoireName;

  const RepertoireDetail({
    super.key,
    required this.repertoireId,
    required this.repertoireName,
  });

  @override
  State<RepertoireDetail> createState() => _RepertoireDetailState();
}

class _RepertoireDetailState extends State<RepertoireDetail> {
  late Future<List<Map<String, dynamic>>> entries;

  @override
  void initState() {
    super.initState();
    entries = _loadEntries();
  }

  Future<List<Map<String, dynamic>>> _loadEntries() async {
    final rows = await Supabase.instance.client.from('repertoire_songs')
        .select('song_id, songs(id, title, artist, category, song_key, lyrics, chords, source_url)')
        .eq('repertoire_id', widget.repertoireId)
        .order('position');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _remove(String songId) async {
    try {
      await Supabase.instance.client.from('repertoire_songs')
          .delete().eq('repertoire_id', widget.repertoireId)
          .eq('song_id', songId);
      setState(() => entries = _loadEntries());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo quitar la canción: ' + error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.repertoireName)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('No se pudo cargar: ' + snapshot.error.toString()));
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return const Center(child: Text('Este repertorio todavía está vacío.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final song = row['songs'] == null
                ? null
                : Song.fromMap(Map<String, dynamic>.from(row['songs']));
            if (song == null) return const SizedBox.shrink();
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.key),
                trailing: IconButton(
                  tooltip: 'Quitar del repertorio',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _remove(song.id),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

,
            multiLine: true,
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    return RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}').hasMatch(lyricText);
  }

  Future<void> _reviewSong(Song song, bool approve) async {
    if (approve && !_hasIntegratedChordSheet(song.chords)) {
      _showMessage(
        'No se puede aprobar: falta una hoja completa con letra y acordes integrados verificados.',
      );
      return;
    }
    try {
      await Supabase.instance.client.from('songs').update({
        'status': approve ? 'approved' : 'rejected',
        'reviewed_by': currentUser!.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', song.id);
      await _loadAccountData();
      await _loadSongs();
      _showMessage(approve ? 'Canción aprobada y publicada.' : 'Canción rechazada.');
    } catch (error) {
      _showMessage('No se pudo revisar: ' + _friendlyError(error));
    }
  }

  Future<bool> _toggleFavorite(Song song) async {
    final user = currentUser;
    if (user == null) {
      _showMessage('Inicia sesión para guardar canciones favoritas.');
      return false;
    }
    final wasFavorite = favoriteIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteIds.remove(song.id);
      } else {
        favoriteIds.add(song.id);
      }
    });
    try {
      if (wasFavorite) {
        await Supabase.instance.client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('song_id', song.id);
      } else {
        await Supabase.instance.client.from('favorites').insert({
          'user_id': user.id,
          'song_id': song.id,
        });
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        if (wasFavorite) {
          favoriteIds.add(song.id);
        } else {
          favoriteIds.remove(song.id);
        }
      });
      _showMessage('No se pudo actualizar el favorito: ${_friendlyError(error)}');
      return false;
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('SocketException') ||
        value.contains('Failed host lookup') ||
        value.contains('Network is unreachable')) {
      return 'Error de red (diagnóstico): $value';
    }
    if (value.contains('relation') && value.contains('does not exist')) {
      return 'Falta configurar la base de datos de STRA en Supabase.';
    }
    if (value.contains('permission denied') ||
        value.contains('row-level security') ||
        value.contains('RLS')) {
      return 'Supabase ha bloqueado esta operación por sus permisos de seguridad.';
    }
    if (value.contains('Invalid login credentials')) {
      return 'El correo o la contraseña no son correctos.';
    }
    if (value.contains('Email not confirmed')) {
      return 'Confirma tu correo electrónico antes de iniciar sesión.';
    }
    return value.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final Widget page = switch (tab) {
      0 => _home(),
      1 => _search(),
      2 => _contribute(),
      _ => _profile(),
    };

    // La aplicación es una biblioteca privada: sin sesión solo se muestra el acceso.
    if (currentUser == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                  ),
                  const SizedBox(height: 22),
                  const Text('STRA',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text('Tu biblioteca privada de canciones, acordes y repertorios.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFAAAAAA), height: 1.5)),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _showAuthDialog,
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Entrar a mi biblioteca'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Aportar',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget _home() => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFF202020),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('STRA',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                  fontSize: 17,
                                  color: Color(0xFFF2F2F2))),
                          Text('',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 3,
                                  fontSize: 10,
                                  color: Color(0xFFAAAAAA))),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => setState(() => tab = 3),
                        icon: const Icon(Icons.account_circle_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Text('La música que une\na la iglesia.',
                      style: TextStyle(
                          fontSize: 30,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text(
                    'Encuentra canciones, tonos y recursos para tu próximo tiempo de alabanza.',
                    style: TextStyle(
                        color: Color(0xFFAAAAAA), height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  InkWell(
                    onTap: () => setState(() => tab = 1),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                          color: const Color(0xFF171717),
                          borderRadius: BorderRadius.circular(16)),
                      child: const Row(
                        children: [
                          Icon(Icons.search, color: Color(0xFFAAAAAA)),
                          SizedBox(width: 10),
                          Text('Buscar canciones o artistas...',
                              style: TextStyle(color: Color(0xFF888888))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(21),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        Color(0xFF303030),
                        Color(0xFF111111)
                      ]),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA TU EQUIPO DE STRA',
                            style: TextStyle(
                                color: Color(0xFFCFDDF0),
                                fontSize: 10,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 10),
                        Text('Prepara el repertorio\ncon propósito.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 12),
                        Text('Canciones · Tonos · Acordes',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Text('Canciones aprobadas',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFFF2F2F2))),
                      const Spacer(),
                      TextButton(
                          onPressed: _loadSongs,
                          child: const Text('Actualizar')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _catalogueStatus(),
            ),
          ),
          if (!loadingSongs && songsError == null && catalogue.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _songTile(catalogue[index]),
                  childCount: catalogue.length > 10 ? 10 : catalogue.length,
                ),
              ),
            ),
        ],
      );

  Widget _catalogueStatus() {
    if (loadingSongs) {
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()));
    }
    if (songsError != null) {
      return Column(children: [
        Text(songsError!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: _loadSongs, child: const Text('Reintentar')),
      ]);
    }
    if (catalogue.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
            'Todavía no hay canciones aprobadas. ¡Puedes ser de los primeros en aportar!'),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _search() {
    final found = catalogue
        .where((song) =>
            '${song.title} ${song.artist} ${song.category}'
                .toLowerCase()
                .contains(query.toLowerCase()))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Explorar canciones',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text('Busca por título, artista o categoría.',
              style: TextStyle(color: Color(0xFFAAAAAA))),
          const SizedBox(height: 18),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              hintText: '¿Qué canción buscas?',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF171717),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: loadingSongs
                ? const Center(child: CircularProgressIndicator())
                : songsError != null
                    ? Center(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            Text(songsError!),
                            TextButton(
                                onPressed: _loadSongs,
                                child: const Text('Reintentar')),
                          ]))
                    : found.isEmpty
                        ? const Center(
                            child: Text(
                                'No hay canciones aprobadas que coincidan.'))
                        : ListView(
                            children: found.map(_songTile).toList()),
          ),
        ],
      ),
    );
  }

  Widget _songTile(Song song) => Card(
        color: const Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Color(0xFF292929), width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF343434), Color(0xFF1D1D1D)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF454545)),
            ),
            child: const Icon(Icons.music_note_rounded,
                color: Color(0xFFE0E0E0), size: 25),
          ),
          title: Text(
            song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFF5F5F5),
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${song.artist}  ·  ${song.category}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12),
            ),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF292929),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF505050)),
            ),
            child: Text(
              song.key.trim().isEmpty ? '—' : song.key,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SongDetail(
                song: song,
                isFavorite: favoriteIds.contains(song.id),
                onToggleFavorite: () => _toggleFavorite(song),
                onAddToRepertoire: () => _addSongToRepertoire(song),
              ),
            ),
          ),
        ),
      );

  Widget _contribute() => ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Text('Aporta una canción',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text(
              'Comparte la letra con los acordes colocados encima de cada frase. Cada propuesta será revisada antes de publicarse.',
              style: TextStyle(
                  color: Color(0xFFAAAAAA), height: 1.45)),
          const SizedBox(height: 22),
          _field(titleController, 'Título de la canción'),
          const SizedBox(height: 12),
          _field(artistController, 'Artista o ministerio'),
          const SizedBox(height: 12),
          _field(categoryController, 'Categoría (ej. Adoración, Alabanza, Himnos)'),
          const SizedBox(height: 12),
          _field(keyController, 'Tonalidad (opcional)'),
          const SizedBox(height: 12),
          _field(chordsController, 'Letra + acordes (pon los acordes encima de cada frase)', lines: 14),
          const SizedBox(height: 12),
          _field(sourceController, 'Enlace de referencia (opcional)'),
          const SizedBox(height: 18),
          FilledButton.icon(
              onPressed: _submitSong,
              icon: const Icon(Icons.send),
              label: const Text('Enviar para revisión')),
          const SizedBox(height: 10),
          const Center(
              child: Text('Publicación sujeta a moderación',
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF8A97A8)))),
        ],
      );

  Widget _field(TextEditingController controller, String hint,
          {int lines = 1}) =>
      TextField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: const Color(0xFF171717),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none),
        ),
      );

  Widget _profile() {
    final user = currentUser;
    final favorites =
        catalogue.where((song) => favoriteIds.contains(song.id)).toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Tu espacio',
            style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF2F2F2))),
        const SizedBox(height: 18),
        const CircleAvatar(
            radius: 34,
            backgroundColor: Color(0xFF202020),
            child: Icon(Icons.person,
                size: 36, color: Color(0xFFC7C7C7))),
        const SizedBox(height: 14),
        Text(
            user == null
                ? 'Bienvenido a STRA'
                : user.email ?? 'Cuenta conectada',
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          user == null
              ? 'Inicia sesión para guardar favoritos y enviar canciones.'
              : 'Tu cuenta ya puede guardar favoritos y enviar canciones.',
          style: const TextStyle(
              color: Color(0xFFAAAAAA), height: 1.5),
        ),
        const SizedBox(height: 22),
        if (user == null)
          FilledButton.icon(
              onPressed: _showAuthDialog,
              icon: const Icon(Icons.login),
              label: const Text('Iniciar sesión'))
        else
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (error) {
                _showMessage(_friendlyError(error));
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        const SizedBox(height: 24),
        Row(children: [
          const Text('Tus canciones favoritas',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
              onPressed: _loadFavorites,
              icon: const Icon(Icons.refresh)),
        ]),
        if (loadingFavorites)
          const Center(child: CircularProgressIndicator())
        else if (user == null)
          const Text('Inicia sesión para consultar tus favoritos.')
        else if (favorites.isEmpty)
          const Text('Aún no has guardado canciones.')
        else
          ...favorites.map(_songTile),
        const SizedBox(height: 24),
        Row(children: [
          const Expanded(child: Text('Mis repertorios',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _createRepertoire, icon: const Icon(Icons.add_circle_outline)),
        ]),
        if (repertoires.isEmpty)
          const Text('Todavía no has creado repertorios.')
        else
          ...repertoires.map((r) => Card(
            color: const Color(0xFF171717), elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.queue_music, color: Color(0xFFC7C7C7)),
              title: Text(r['name']?.toString() ?? ''),
              subtitle: Text(r['description']?.toString() ?? 'Tu lista personal de canciones'),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RepertoireDetail(
                  repertoireId: r['id'].toString(),
                  repertoireName: r['name']?.toString() ?? 'Repertorio',
                ),
              )),
              trailing: IconButton(
                tooltip: 'Eliminar repertorio',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar repertorio'),
                      content: const Text('Se eliminará este repertorio y su lista de canciones.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
                      ],
                    ),
                  );
                  if (yes == true) {
                    try {
                      await Supabase.instance.client.from('repertoires')
                          .delete().eq('id', r['id']);
                      await _loadAccountData();
                    } catch (error) {
                      _showMessage('No se pudo eliminar: ' + _friendlyError(error));
                    }
                  }
                },
              ),
            ),
          )),
        if (isModerator) ...[
          const SizedBox(height: 24),
          Row(children: [
            const Expanded(child: Text('Panel de moderación',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            Text(pendingSongs.length.toString() + ' pendientes'),
            IconButton(onPressed: _loadAccountData, icon: const Icon(Icons.refresh)),
          ]),
          if (pendingSongs.isEmpty)
            const Text('No hay canciones pendientes de revisión.')
          else
            ...pendingSongs.map((song) => Card(
              color: const Color(0xFF171717), elevation: 0,
              child: ListTile(
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.category),
                trailing: Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'Rechazar', onPressed: () => _reviewSong(song, false),
                      icon: const Icon(Icons.close, color: Colors.red)),
                  IconButton(tooltip: 'Aprobar', onPressed: () => _reviewSong(song, true),
                      icon: const Icon(Icons.check_circle, color: Colors.green)),
                ]),
              ),
            )),
        ],
      ],
    );
  }

  Future<void> _showAuthDialog() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    var busy = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Tu cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico'),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Contraseña'),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(errorText!,
                    style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validEmail(email)) {
                  setDialogState(() => errorText = 'Introduce un correo electrónico válido.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.resetPasswordForEmail(email);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _showMessage('Si el correo está registrado, recibirás instrucciones para recuperar la contraseña.');
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Recuperar contraseña'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validCredentials(email, passwordController.text)) {
                  setDialogState(() => errorText =
                      'Introduce un correo válido y una contraseña de al menos 6 caracteres.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.signInWithPassword(
                    email: email,
                    password: passwordController.text,
                  );
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Iniciar sesión'),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    passwordController.dispose();
  }

  bool _validEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  bool _validCredentials(String email, String password) =>
      _validEmail(email) && password.length >= 6;

  Future<void> _submitSong() async {
    if (titleController.text.trim().isEmpty) {
      _showMessage('Escribe al menos el título de la canción.');
      return;
    }
    final user = currentUser;
    if (user == null) {
      setState(() => tab = 3);
      _showMessage(
          'Inicia sesión desde tu perfil para continuar.');
      return;
    }
    try {
      await Supabase.instance.client.from('songs').insert({
        'title': titleController.text.trim(),
        'category': categoryController.text.trim().isEmpty ? 'Adoración' : categoryController.text.trim(),
        'artist': artistController.text.trim().isEmpty
            ? null
            : artistController.text.trim(),
        'song_key':
            keyController.text.trim().isEmpty ? null : keyController.text.trim(),
        // Formato unificado: acordes y letra juntos, tal como se muestran
        // en el cancionero. Se conserva el espaciado y los saltos de línea.
        'lyrics': null,
        'chords': chordsController.text.trim().isEmpty
            ? null
            : chordsController.text.trim(),
        'source_url': sourceController.text.trim().isEmpty
            ? null
            : sourceController.text.trim(),
        'submitted_by': user.id,
        'status': 'pending',
      });
      titleController.clear();
      artistController.clear();
      keyController.clear();
      lyricsController.clear();
      chordsController.clear();
      sourceController.clear();
      categoryController.text = 'Adoración';
      if (mounted) {
        _showMessage(
            '¡Canción enviada! Quedará pendiente hasta que sea revisada.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('No se pudo enviar: ${_friendlyError(error)}');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class SongDetail extends StatefulWidget {
  final Song song;
  final bool isFavorite;
  final Future<bool> Function() onToggleFavorite;
  final VoidCallback onAddToRepertoire;

  const SongDetail({
    super.key,
    required this.song,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToRepertoire,
  });

  @override
  State<SongDetail> createState() => _SongDetailState();
}

class _SongDetailState extends State<SongDetail> {
  late bool isFavorite;
  bool updatingFavorite = false;
  bool liveMode = false;
  int transpose = 0;

  static const List<String> _sharpNotes = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  static const Map<String, int> _noteValues = {
    'C': 0, 'B#': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3,
    'E': 4, 'Fb': 4, 'F': 5, 'E#': 5, 'F#': 6, 'Gb': 6, 'G': 7,
    'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11, 'Cb': 11,
  };

  @override
  void initState() {
    super.initState();
    isFavorite = widget.isFavorite;
  }

  String _transposeNote(String note, int amount) {
    final value = _noteValues[note];
    if (value == null) return note;
    return _sharpNotes[(value + amount % 12 + 12) % 12];
  }

  String _transposeChordSheet(String source) {
    if (transpose == 0) return source;
    final chordRoot = RegExp(
      r'(?<![A-Za-z])([A-G])([#b]?)(?=(?:m|maj|min|dim|aug|sus|add|6|7|9|11|13|\+|°|/|\b))',
    );
    return source.replaceAllMapped(chordRoot, (match) {
      final original = '${match.group(1)}${match.group(2) ?? ''}';
      return _transposeNote(original, transpose);
    });
  }

  String _displayKey(String source) {
    if (source.trim().isEmpty || source == '—' || transpose == 0) {
      return source.isEmpty ? '—' : source;
    }
    final match = RegExp(r'^([A-G])([#b]?)(.*)$').firstMatch(source.trim());
    if (match == null) return source;
    final root = '${match.group(1)}${match.group(2) ?? ''}';
    return '${_transposeNote(root, transpose)}${match.group(3) ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final background = const Color(0xFF080808);
    final foreground = Colors.white;
    final muted = Colors.white70;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: const Color(0xFF080808),
        foregroundColor: Colors.white,
        title: Text(liveMode ? 'Modo directo' : 'Canción'),
        actions: [
          IconButton(
            tooltip: liveMode ? 'Salir del modo directo' : 'Modo directo',
            onPressed: () => setState(() => liveMode = !liveMode),
            icon: Icon(liveMode ? Icons.visibility_off : Icons.visibility),
          ),
          IconButton(tooltip: 'Añadir a repertorio', onPressed: widget.onAddToRepertoire, icon: const Icon(Icons.playlist_add)),
          IconButton(
            tooltip: isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
            onPressed: updatingFavorite ? null : () async {
              setState(() => updatingFavorite = true);
              final saved = await widget.onToggleFavorite();
              if (!mounted) return;
              setState(() { if (saved) isFavorite = !isFavorite; updatingFavorite = false; });
            },
            icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(liveMode ? 18 : 22),
        children: [
          Text(song.title, style: TextStyle(fontSize: liveMode ? 32 : 28, height: 1.12, fontWeight: FontWeight.w800, color: foreground)),
          const SizedBox(height: 7),
          Text(song.artist, style: TextStyle(color: muted, fontSize: liveMode ? 18 : 14)),
          const SizedBox(height: 12),
          if (song.sourceUrl.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(song.sourceUrl);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Consultar fuente de acordes'),
            )),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('Tonalidad: ${_displayKey(song.key)}')),
            Chip(label: Text(song.category)),
            if (transpose != 0) Chip(label: Text('${transpose > 0 ? '+' : ''}${transpose} semitonos')),
          ]),
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFF171717),
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Transponer tono', style: TextStyle(color: foreground, fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'Bajar un semitono', onPressed: () => setState(() => transpose--), icon: Icon(Icons.remove_circle_outline, color: foreground)),
                Text('${transpose > 0 ? '+' : ''}${transpose}', style: TextStyle(color: foreground, fontWeight: FontWeight.bold)),
                IconButton(tooltip: 'Subir un semitono', onPressed: () => setState(() => transpose++), icon: Icon(Icons.add_circle_outline, color: foreground)),
                TextButton(onPressed: transpose == 0 ? null : () => setState(() => transpose = 0), child: const Text('Reset')),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (song.chords.trim().isNotEmpty)
            _contentCard('Letra y acordes', _transposeChordSheet(song.chords), liveMode, foreground),
          // Compatibilidad con canciones antiguas que guardaban la letra
          // y los acordes en campos separados.
          if (song.lyrics.trim().isNotEmpty && song.chords.trim().isEmpty)
            _contentCard('Letra', song.lyrics, liveMode, foreground),
          if (song.lyrics.trim().isEmpty && song.chords.trim().isEmpty)
            Container(
              width: double.infinity, padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(18)),
              child: Text('Esta canción todavía no tiene letra ni acordes publicados.', style: TextStyle(color: muted, height: 1.5)),
            ),
        ],
      ),
    );
  }

  bool _isChordOnlyLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;
    final tokens = trimmed.split(RegExp(r'\s+'));
    final chordToken = RegExp(
      r'^[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/(?:[A-G](?:#|b)?))?',
    );
    return tokens.every((token) {
      final match = chordToken.matchAsPrefix(token);
      return match != null && match.end == token.length;
    });
  }

  TextSpan _formattedChordSheet(String body, TextStyle baseStyle) {
    final normalizedBody = body.replaceAll(r'\\n', '\n').replaceAll(r'\n', '\n');
    final lines = normalizedBody.split('\n');
    final spans = <TextSpan>[];
    final chordStyle = baseStyle.copyWith(
      color: const Color(0xFF69AFFF),
      fontWeight: FontWeight.w700,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_isChordOnlyLine(line)) {
        spans.add(TextSpan(text: line, style: chordStyle));
      } else {
        final intro = RegExp(r'^(\s*Intro:\s*)(.*)', caseSensitive: false)
            .firstMatch(line);
        if (intro != null && intro.group(2)!.trim().isNotEmpty) {
          spans.add(TextSpan(text: intro.group(1), style: baseStyle));
          spans.add(TextSpan(text: intro.group(2), style: chordStyle));
        } else {
          final inlineChord = RegExp(
            r'\[([A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/[A-G](?:#|b)?)?)\]',
          );
          var cursor = 0;
          for (final match in inlineChord.allMatches(line)) {
            if (match.start > cursor) {
              spans.add(TextSpan(text: line.substring(cursor, match.start), style: baseStyle));
            }
            spans.add(TextSpan(text: match.group(1), style: chordStyle));
            cursor = match.end;
          }
          if (cursor < line.length) {
            spans.add(TextSpan(text: line.substring(cursor), style: baseStyle));
          }
        }
      }
      if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  Widget _contentCard(String heading, String body, bool dark, Color foreground) {
    final textStyle = TextStyle(
      color: foreground,
      height: dark ? 1.85 : 1.6,
      fontSize: dark ? (heading == 'Letra y acordes' ? 16 : 21) : 15,
      fontFamily: (heading == 'Acordes' || heading == 'Letra y acordes')
          ? 'monospace'
          : null,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              color: foreground,
              fontWeight: FontWeight.bold,
              fontSize: dark ? 20 : 17,
            ),
          ),
          const SizedBox(height: 12),
          if (heading == 'Letra y acordes')
            SelectableText.rich(_formattedChordSheet(body, textStyle))
          else
            SelectableText(body, style: textStyle),
        ],
      ),
    );
  }
}
class RepertoireDetail extends StatefulWidget {
  final String repertoireId;
  final String repertoireName;

  const RepertoireDetail({
    super.key,
    required this.repertoireId,
    required this.repertoireName,
  });

  @override
  State<RepertoireDetail> createState() => _RepertoireDetailState();
}

class _RepertoireDetailState extends State<RepertoireDetail> {
  late Future<List<Map<String, dynamic>>> entries;

  @override
  void initState() {
    super.initState();
    entries = _loadEntries();
  }

  Future<List<Map<String, dynamic>>> _loadEntries() async {
    final rows = await Supabase.instance.client.from('repertoire_songs')
        .select('song_id, songs(id, title, artist, category, song_key, lyrics, chords, source_url)')
        .eq('repertoire_id', widget.repertoireId)
        .order('position');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _remove(String songId) async {
    try {
      await Supabase.instance.client.from('repertoire_songs')
          .delete().eq('repertoire_id', widget.repertoireId)
          .eq('song_id', songId);
      setState(() => entries = _loadEntries());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo quitar la canción: ' + error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.repertoireName)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('No se pudo cargar: ' + snapshot.error.toString()));
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return const Center(child: Text('Este repertorio todavía está vacío.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final song = row['songs'] == null
                ? null
                : Song.fromMap(Map<String, dynamic>.from(row['songs']));
            if (song == null) return const SizedBox.shrink();
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.key),
                trailing: IconButton(
                  tooltip: 'Quitar del repertorio',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _remove(song.id),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

), '')
        .trim();
    return RegExp(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}').hasMatch(lyricText);
  }

  Future<void> _reviewSong(Song song, bool approve) async {
    if (approve && !_hasIntegratedChordSheet(song.chords)) {
      _showMessage(
        'No se puede aprobar: falta una hoja completa con letra y acordes integrados verificados.',
      );
      return;
    }
    try {
      await Supabase.instance.client.from('songs').update({
        'status': approve ? 'approved' : 'rejected',
        'reviewed_by': currentUser!.id,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', song.id);
      await _loadAccountData();
      await _loadSongs();
      _showMessage(approve ? 'Canción aprobada y publicada.' : 'Canción rechazada.');
    } catch (error) {
      _showMessage('No se pudo revisar: ' + _friendlyError(error));
    }
  }

  Future<bool> _toggleFavorite(Song song) async {
    final user = currentUser;
    if (user == null) {
      _showMessage('Inicia sesión para guardar canciones favoritas.');
      return false;
    }
    final wasFavorite = favoriteIds.contains(song.id);
    setState(() {
      if (wasFavorite) {
        favoriteIds.remove(song.id);
      } else {
        favoriteIds.add(song.id);
      }
    });
    try {
      if (wasFavorite) {
        await Supabase.instance.client
            .from('favorites')
            .delete()
            .eq('user_id', user.id)
            .eq('song_id', song.id);
      } else {
        await Supabase.instance.client.from('favorites').insert({
          'user_id': user.id,
          'song_id': song.id,
        });
      }
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() {
        if (wasFavorite) {
          favoriteIds.add(song.id);
        } else {
          favoriteIds.remove(song.id);
        }
      });
      _showMessage('No se pudo actualizar el favorito: ${_friendlyError(error)}');
      return false;
    }
  }

  String _friendlyError(Object error) {
    final value = error.toString();
    if (value.contains('SocketException') ||
        value.contains('Failed host lookup') ||
        value.contains('Network is unreachable')) {
      return 'Error de red (diagnóstico): $value';
    }
    if (value.contains('relation') && value.contains('does not exist')) {
      return 'Falta configurar la base de datos de STRA en Supabase.';
    }
    if (value.contains('permission denied') ||
        value.contains('row-level security') ||
        value.contains('RLS')) {
      return 'Supabase ha bloqueado esta operación por sus permisos de seguridad.';
    }
    if (value.contains('Invalid login credentials')) {
      return 'El correo o la contraseña no son correctos.';
    }
    if (value.contains('Email not confirmed')) {
      return 'Confirma tu correo electrónico antes de iniciar sesión.';
    }
    return value.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final Widget page = switch (tab) {
      0 => _home(),
      1 => _search(),
      2 => _contribute(),
      _ => _profile(),
    };

    // La aplicación es una biblioteca privada: sin sesión solo se muestra el acceso.
    if (currentUser == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(24), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                  ),
                  const SizedBox(height: 22),
                  const Text('STRA',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text('Tu biblioteca privada de canciones, acordes y repertorios.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFAAAAAA), height: 1.5)),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _showAuthDialog,
                    icon: const Icon(Icons.lock_open),
                    label: const Text('Entrar a mi biblioteca'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() => tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Inicio',
          ),
          NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Aportar',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }

  Widget _home() => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: const Color(0xFF202020),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ClipRRect(borderRadius: BorderRadius.circular(15), child: Image.asset('assets/stra_logo.png', fit: BoxFit.cover)),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('STRA',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2,
                                  fontSize: 17,
                                  color: Color(0xFFF2F2F2))),
                          Text('',
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 3,
                                  fontSize: 10,
                                  color: Color(0xFFAAAAAA))),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => setState(() => tab = 3),
                        icon: const Icon(Icons.account_circle_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Text('La música que une\na la iglesia.',
                      style: TextStyle(
                          fontSize: 30,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF2F2F2))),
                  const SizedBox(height: 10),
                  const Text(
                    'Encuentra canciones, tonos y recursos para tu próximo tiempo de alabanza.',
                    style: TextStyle(
                        color: Color(0xFFAAAAAA), height: 1.45),
                  ),
                  const SizedBox(height: 22),
                  InkWell(
                    onTap: () => setState(() => tab = 1),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(17),
                      decoration: BoxDecoration(
                          color: const Color(0xFF171717),
                          borderRadius: BorderRadius.circular(16)),
                      child: const Row(
                        children: [
                          Icon(Icons.search, color: Color(0xFFAAAAAA)),
                          SizedBox(width: 10),
                          Text('Buscar canciones o artistas...',
                              style: TextStyle(color: Color(0xFF888888))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(21),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [
                        Color(0xFF303030),
                        Color(0xFF111111)
                      ]),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PARA TU EQUIPO DE STRA',
                            style: TextStyle(
                                color: Color(0xFFCFDDF0),
                                fontSize: 10,
                                letterSpacing: 1.4,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 10),
                        Text('Prepara el repertorio\ncon propósito.',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold)),
                        SizedBox(height: 12),
                        Text('Canciones · Tonos · Acordes',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Text('Canciones aprobadas',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Color(0xFFF2F2F2))),
                      const Spacer(),
                      TextButton(
                          onPressed: _loadSongs,
                          child: const Text('Actualizar')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _catalogueStatus(),
            ),
          ),
          if (!loadingSongs && songsError == null && catalogue.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _songTile(catalogue[index]),
                  childCount: catalogue.length > 10 ? 10 : catalogue.length,
                ),
              ),
            ),
        ],
      );

  Widget _catalogueStatus() {
    if (loadingSongs) {
      return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()));
    }
    if (songsError != null) {
      return Column(children: [
        Text(songsError!, style: const TextStyle(color: Colors.red)),
        TextButton(onPressed: _loadSongs, child: const Text('Reintentar')),
      ]);
    }
    if (catalogue.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
            'Todavía no hay canciones aprobadas. ¡Puedes ser de los primeros en aportar!'),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _search() {
    final found = catalogue
        .where((song) =>
            '${song.title} ${song.artist} ${song.category}'
                .toLowerCase()
                .contains(query.toLowerCase()))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Explorar canciones',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text('Busca por título, artista o categoría.',
              style: TextStyle(color: Color(0xFFAAAAAA))),
          const SizedBox(height: 18),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              hintText: '¿Qué canción buscas?',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF171717),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: loadingSongs
                ? const Center(child: CircularProgressIndicator())
                : songsError != null
                    ? Center(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                            Text(songsError!),
                            TextButton(
                                onPressed: _loadSongs,
                                child: const Text('Reintentar')),
                          ]))
                    : found.isEmpty
                        ? const Center(
                            child: Text(
                                'No hay canciones aprobadas que coincidan.'))
                        : ListView(
                            children: found.map(_songTile).toList()),
          ),
        ],
      ),
    );
  }

  Widget _songTile(Song song) => Card(
        color: const Color(0xFF171717),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(19),
          side: const BorderSide(color: Color(0xFF292929), width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF343434), Color(0xFF1D1D1D)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF454545)),
            ),
            child: const Icon(Icons.music_note_rounded,
                color: Color(0xFFE0E0E0), size: 25),
          ),
          title: Text(
            song.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFF5F5F5),
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${song.artist}  ·  ${song.category}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFAAAAAA), fontSize: 12),
            ),
          ),
          trailing: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF292929),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF505050)),
            ),
            child: Text(
              song.key.trim().isEmpty ? '—' : song.key,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => SongDetail(
                song: song,
                isFavorite: favoriteIds.contains(song.id),
                onToggleFavorite: () => _toggleFavorite(song),
                onAddToRepertoire: () => _addSongToRepertoire(song),
              ),
            ),
          ),
        ),
      );

  Widget _contribute() => ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const Text('Aporta una canción',
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2F2F2))),
          const SizedBox(height: 8),
          const Text(
              'Comparte la letra con los acordes colocados encima de cada frase. Cada propuesta será revisada antes de publicarse.',
              style: TextStyle(
                  color: Color(0xFFAAAAAA), height: 1.45)),
          const SizedBox(height: 22),
          _field(titleController, 'Título de la canción'),
          const SizedBox(height: 12),
          _field(artistController, 'Artista o ministerio'),
          const SizedBox(height: 12),
          _field(categoryController, 'Categoría (ej. Adoración, Alabanza, Himnos)'),
          const SizedBox(height: 12),
          _field(keyController, 'Tonalidad (opcional)'),
          const SizedBox(height: 12),
          _field(chordsController, 'Letra + acordes (pon los acordes encima de cada frase)', lines: 14),
          const SizedBox(height: 12),
          _field(sourceController, 'Enlace de referencia (opcional)'),
          const SizedBox(height: 18),
          FilledButton.icon(
              onPressed: _submitSong,
              icon: const Icon(Icons.send),
              label: const Text('Enviar para revisión')),
          const SizedBox(height: 10),
          const Center(
              child: Text('Publicación sujeta a moderación',
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF8A97A8)))),
        ],
      );

  Widget _field(TextEditingController controller, String hint,
          {int lines = 1}) =>
      TextField(
        controller: controller,
        maxLines: lines,
        decoration: InputDecoration(
          hintText: hint,
          filled: true,
          fillColor: const Color(0xFF171717),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none),
        ),
      );

  Widget _profile() {
    final user = currentUser;
    final favorites =
        catalogue.where((song) => favoriteIds.contains(song.id)).toList();
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const Text('Tu espacio',
            style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF2F2F2))),
        const SizedBox(height: 18),
        const CircleAvatar(
            radius: 34,
            backgroundColor: Color(0xFF202020),
            child: Icon(Icons.person,
                size: 36, color: Color(0xFFC7C7C7))),
        const SizedBox(height: 14),
        Text(
            user == null
                ? 'Bienvenido a STRA'
                : user.email ?? 'Cuenta conectada',
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          user == null
              ? 'Inicia sesión para guardar favoritos y enviar canciones.'
              : 'Tu cuenta ya puede guardar favoritos y enviar canciones.',
          style: const TextStyle(
              color: Color(0xFFAAAAAA), height: 1.5),
        ),
        const SizedBox(height: 22),
        if (user == null)
          FilledButton.icon(
              onPressed: _showAuthDialog,
              icon: const Icon(Icons.login),
              label: const Text('Iniciar sesión'))
        else
          OutlinedButton.icon(
            onPressed: () async {
              try {
                await Supabase.instance.client.auth.signOut();
              } catch (error) {
                _showMessage(_friendlyError(error));
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
          ),
        const SizedBox(height: 24),
        Row(children: [
          const Text('Tus canciones favoritas',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
              onPressed: _loadFavorites,
              icon: const Icon(Icons.refresh)),
        ]),
        if (loadingFavorites)
          const Center(child: CircularProgressIndicator())
        else if (user == null)
          const Text('Inicia sesión para consultar tus favoritos.')
        else if (favorites.isEmpty)
          const Text('Aún no has guardado canciones.')
        else
          ...favorites.map(_songTile),
        const SizedBox(height: 24),
        Row(children: [
          const Expanded(child: Text('Mis repertorios',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          IconButton(onPressed: _createRepertoire, icon: const Icon(Icons.add_circle_outline)),
        ]),
        if (repertoires.isEmpty)
          const Text('Todavía no has creado repertorios.')
        else
          ...repertoires.map((r) => Card(
            color: const Color(0xFF171717), elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.queue_music, color: Color(0xFFC7C7C7)),
              title: Text(r['name']?.toString() ?? ''),
              subtitle: Text(r['description']?.toString() ?? 'Tu lista personal de canciones'),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RepertoireDetail(
                  repertoireId: r['id'].toString(),
                  repertoireName: r['name']?.toString() ?? 'Repertorio',
                ),
              )),
              trailing: IconButton(
                tooltip: 'Eliminar repertorio',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar repertorio'),
                      content: const Text('Se eliminará este repertorio y su lista de canciones.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
                      ],
                    ),
                  );
                  if (yes == true) {
                    try {
                      await Supabase.instance.client.from('repertoires')
                          .delete().eq('id', r['id']);
                      await _loadAccountData();
                    } catch (error) {
                      _showMessage('No se pudo eliminar: ' + _friendlyError(error));
                    }
                  }
                },
              ),
            ),
          )),
        if (isModerator) ...[
          const SizedBox(height: 24),
          Row(children: [
            const Expanded(child: Text('Panel de moderación',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            Text(pendingSongs.length.toString() + ' pendientes'),
            IconButton(onPressed: _loadAccountData, icon: const Icon(Icons.refresh)),
          ]),
          if (pendingSongs.isEmpty)
            const Text('No hay canciones pendientes de revisión.')
          else
            ...pendingSongs.map((song) => Card(
              color: const Color(0xFF171717), elevation: 0,
              child: ListTile(
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.category),
                trailing: Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'Rechazar', onPressed: () => _reviewSong(song, false),
                      icon: const Icon(Icons.close, color: Colors.red)),
                  IconButton(tooltip: 'Aprobar', onPressed: () => _reviewSong(song, true),
                      icon: const Icon(Icons.check_circle, color: Colors.green)),
                ]),
              ),
            )),
        ],
      ],
    );
  }

  Future<void> _showAuthDialog() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    var busy = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Tu cuenta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico'),
              ),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Contraseña'),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 10),
                Text(errorText!,
                    style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validEmail(email)) {
                  setDialogState(() => errorText = 'Introduce un correo electrónico válido.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.resetPasswordForEmail(email);
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                  _showMessage('Si el correo está registrado, recibirás instrucciones para recuperar la contraseña.');
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Recuperar contraseña'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: busy ? null : () async {
                final email = emailController.text.trim();
                if (!_validCredentials(email, passwordController.text)) {
                  setDialogState(() => errorText =
                      'Introduce un correo válido y una contraseña de al menos 6 caracteres.');
                  return;
                }
                setDialogState(() { busy = true; errorText = null; });
                try {
                  await Supabase.instance.client.auth.signInWithPassword(
                    email: email,
                    password: passwordController.text,
                  );
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  setDialogState(() { busy = false; errorText = _friendlyError(error); });
                }
              },
              child: const Text('Iniciar sesión'),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    passwordController.dispose();
  }

  bool _validEmail(String email) {
    final normalized = email.trim();
    return normalized.contains('@') && normalized.contains('.');
  }

  bool _validCredentials(String email, String password) =>
      _validEmail(email) && password.length >= 6;

  Future<void> _submitSong() async {
    if (titleController.text.trim().isEmpty) {
      _showMessage('Escribe al menos el título de la canción.');
      return;
    }
    final user = currentUser;
    if (user == null) {
      setState(() => tab = 3);
      _showMessage(
          'Inicia sesión desde tu perfil para continuar.');
      return;
    }
    try {
      await Supabase.instance.client.from('songs').insert({
        'title': titleController.text.trim(),
        'category': categoryController.text.trim().isEmpty ? 'Adoración' : categoryController.text.trim(),
        'artist': artistController.text.trim().isEmpty
            ? null
            : artistController.text.trim(),
        'song_key':
            keyController.text.trim().isEmpty ? null : keyController.text.trim(),
        // Formato unificado: acordes y letra juntos, tal como se muestran
        // en el cancionero. Se conserva el espaciado y los saltos de línea.
        'lyrics': null,
        'chords': chordsController.text.trim().isEmpty
            ? null
            : chordsController.text.trim(),
        'source_url': sourceController.text.trim().isEmpty
            ? null
            : sourceController.text.trim(),
        'submitted_by': user.id,
        'status': 'pending',
      });
      titleController.clear();
      artistController.clear();
      keyController.clear();
      lyricsController.clear();
      chordsController.clear();
      sourceController.clear();
      categoryController.text = 'Adoración';
      if (mounted) {
        _showMessage(
            '¡Canción enviada! Quedará pendiente hasta que sea revisada.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage('No se pudo enviar: ${_friendlyError(error)}');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class SongDetail extends StatefulWidget {
  final Song song;
  final bool isFavorite;
  final Future<bool> Function() onToggleFavorite;
  final VoidCallback onAddToRepertoire;

  const SongDetail({
    super.key,
    required this.song,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onAddToRepertoire,
  });

  @override
  State<SongDetail> createState() => _SongDetailState();
}

class _SongDetailState extends State<SongDetail> {
  late bool isFavorite;
  bool updatingFavorite = false;
  bool liveMode = false;
  int transpose = 0;

  static const List<String> _sharpNotes = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  static const Map<String, int> _noteValues = {
    'C': 0, 'B#': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3,
    'E': 4, 'Fb': 4, 'F': 5, 'E#': 5, 'F#': 6, 'Gb': 6, 'G': 7,
    'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11, 'Cb': 11,
  };

  @override
  void initState() {
    super.initState();
    isFavorite = widget.isFavorite;
  }

  String _transposeNote(String note, int amount) {
    final value = _noteValues[note];
    if (value == null) return note;
    return _sharpNotes[(value + amount % 12 + 12) % 12];
  }

  String _transposeChordSheet(String source) {
    if (transpose == 0) return source;
    final chordRoot = RegExp(
      r'(?<![A-Za-z])([A-G])([#b]?)(?=(?:m|maj|min|dim|aug|sus|add|6|7|9|11|13|\+|°|/|\b))',
    );
    return source.replaceAllMapped(chordRoot, (match) {
      final original = '${match.group(1)}${match.group(2) ?? ''}';
      return _transposeNote(original, transpose);
    });
  }

  String _displayKey(String source) {
    if (source.trim().isEmpty || source == '—' || transpose == 0) {
      return source.isEmpty ? '—' : source;
    }
    final match = RegExp(r'^([A-G])([#b]?)(.*)$').firstMatch(source.trim());
    if (match == null) return source;
    final root = '${match.group(1)}${match.group(2) ?? ''}';
    return '${_transposeNote(root, transpose)}${match.group(3) ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.song;
    final background = const Color(0xFF080808);
    final foreground = Colors.white;
    final muted = Colors.white70;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: const Color(0xFF080808),
        foregroundColor: Colors.white,
        title: Text(liveMode ? 'Modo directo' : 'Canción'),
        actions: [
          IconButton(
            tooltip: liveMode ? 'Salir del modo directo' : 'Modo directo',
            onPressed: () => setState(() => liveMode = !liveMode),
            icon: Icon(liveMode ? Icons.visibility_off : Icons.visibility),
          ),
          IconButton(tooltip: 'Añadir a repertorio', onPressed: widget.onAddToRepertoire, icon: const Icon(Icons.playlist_add)),
          IconButton(
            tooltip: isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
            onPressed: updatingFavorite ? null : () async {
              setState(() => updatingFavorite = true);
              final saved = await widget.onToggleFavorite();
              if (!mounted) return;
              setState(() { if (saved) isFavorite = !isFavorite; updatingFavorite = false; });
            },
            icon: Icon(isFavorite ? Icons.favorite : Icons.favorite_border),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(liveMode ? 18 : 22),
        children: [
          Text(song.title, style: TextStyle(fontSize: liveMode ? 32 : 28, height: 1.12, fontWeight: FontWeight.w800, color: foreground)),
          const SizedBox(height: 7),
          Text(song.artist, style: TextStyle(color: muted, fontSize: liveMode ? 18 : 14)),
          const SizedBox(height: 12),
          if (song.sourceUrl.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(song.sourceUrl);
                if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Consultar fuente de acordes'),
            )),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip(label: Text('Tonalidad: ${_displayKey(song.key)}')),
            Chip(label: Text(song.category)),
            if (transpose != 0) Chip(label: Text('${transpose > 0 ? '+' : ''}${transpose} semitonos')),
          ]),
          const SizedBox(height: 8),
          Card(
            color: const Color(0xFF171717),
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Expanded(child: Text('Transponer tono', style: TextStyle(color: foreground, fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'Bajar un semitono', onPressed: () => setState(() => transpose--), icon: Icon(Icons.remove_circle_outline, color: foreground)),
                Text('${transpose > 0 ? '+' : ''}${transpose}', style: TextStyle(color: foreground, fontWeight: FontWeight.bold)),
                IconButton(tooltip: 'Subir un semitono', onPressed: () => setState(() => transpose++), icon: Icon(Icons.add_circle_outline, color: foreground)),
                TextButton(onPressed: transpose == 0 ? null : () => setState(() => transpose = 0), child: const Text('Reset')),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          if (song.chords.trim().isNotEmpty)
            _contentCard('Letra y acordes', _transposeChordSheet(song.chords), liveMode, foreground),
          // Compatibilidad con canciones antiguas que guardaban la letra
          // y los acordes en campos separados.
          if (song.lyrics.trim().isNotEmpty && song.chords.trim().isEmpty)
            _contentCard('Letra', song.lyrics, liveMode, foreground),
          if (song.lyrics.trim().isEmpty && song.chords.trim().isEmpty)
            Container(
              width: double.infinity, padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF171717), borderRadius: BorderRadius.circular(18)),
              child: Text('Esta canción todavía no tiene letra ni acordes publicados.', style: TextStyle(color: muted, height: 1.5)),
            ),
        ],
      ),
    );
  }

  bool _isChordOnlyLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return false;
    final tokens = trimmed.split(RegExp(r'\s+'));
    final chordToken = RegExp(
      r'^[A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/(?:[A-G](?:#|b)?))?',
    );
    return tokens.every((token) {
      final match = chordToken.matchAsPrefix(token);
      return match != null && match.end == token.length;
    });
  }

  TextSpan _formattedChordSheet(String body, TextStyle baseStyle) {
    final normalizedBody = body.replaceAll(r'\\n', '\n').replaceAll(r'\n', '\n');
    final lines = normalizedBody.split('\n');
    final spans = <TextSpan>[];
    final chordStyle = baseStyle.copyWith(
      color: const Color(0xFF69AFFF),
      fontWeight: FontWeight.w700,
    );

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_isChordOnlyLine(line)) {
        spans.add(TextSpan(text: line, style: chordStyle));
      } else {
        final intro = RegExp(r'^(\s*Intro:\s*)(.*)', caseSensitive: false)
            .firstMatch(line);
        if (intro != null && intro.group(2)!.trim().isNotEmpty) {
          spans.add(TextSpan(text: intro.group(1), style: baseStyle));
          spans.add(TextSpan(text: intro.group(2), style: chordStyle));
        } else {
          final inlineChord = RegExp(
            r'\[([A-G](?:#|b)?(?:m|maj|min|dim|aug|sus[24]?|add[0-9]+|[0-9]+)?(?:/[A-G](?:#|b)?)?)\]',
          );
          var cursor = 0;
          for (final match in inlineChord.allMatches(line)) {
            if (match.start > cursor) {
              spans.add(TextSpan(text: line.substring(cursor, match.start), style: baseStyle));
            }
            spans.add(TextSpan(text: match.group(1), style: chordStyle));
            cursor = match.end;
          }
          if (cursor < line.length) {
            spans.add(TextSpan(text: line.substring(cursor), style: baseStyle));
          }
        }
      }
      if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
    }
    return TextSpan(children: spans, style: baseStyle);
  }

  Widget _contentCard(String heading, String body, bool dark, Color foreground) {
    final textStyle = TextStyle(
      color: foreground,
      height: dark ? 1.85 : 1.6,
      fontSize: dark ? (heading == 'Letra y acordes' ? 16 : 21) : 15,
      fontFamily: (heading == 'Acordes' || heading == 'Letra y acordes')
          ? 'monospace'
          : null,
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              color: foreground,
              fontWeight: FontWeight.bold,
              fontSize: dark ? 20 : 17,
            ),
          ),
          const SizedBox(height: 12),
          if (heading == 'Letra y acordes')
            SelectableText.rich(_formattedChordSheet(body, textStyle))
          else
            SelectableText(body, style: textStyle),
        ],
      ),
    );
  }
}
class RepertoireDetail extends StatefulWidget {
  final String repertoireId;
  final String repertoireName;

  const RepertoireDetail({
    super.key,
    required this.repertoireId,
    required this.repertoireName,
  });

  @override
  State<RepertoireDetail> createState() => _RepertoireDetailState();
}

class _RepertoireDetailState extends State<RepertoireDetail> {
  late Future<List<Map<String, dynamic>>> entries;

  @override
  void initState() {
    super.initState();
    entries = _loadEntries();
  }

  Future<List<Map<String, dynamic>>> _loadEntries() async {
    final rows = await Supabase.instance.client.from('repertoire_songs')
        .select('song_id, songs(id, title, artist, category, song_key, lyrics, chords, source_url)')
        .eq('repertoire_id', widget.repertoireId)
        .order('position');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _remove(String songId) async {
    try {
      await Supabase.instance.client.from('repertoire_songs')
          .delete().eq('repertoire_id', widget.repertoireId)
          .eq('song_id', songId);
      setState(() => entries = _loadEntries());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo quitar la canción: ' + error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.repertoireName)),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: entries,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('No se pudo cargar: ' + snapshot.error.toString()));
        }
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) {
          return const Center(child: Text('Este repertorio todavía está vacío.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final song = row['songs'] == null
                ? null
                : Song.fromMap(Map<String, dynamic>.from(row['songs']));
            if (song == null) return const SizedBox.shrink();
            return Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.music_note),
                title: Text(song.title),
                subtitle: Text(song.artist + ' · ' + song.key),
                trailing: IconButton(
                  tooltip: 'Quitar del repertorio',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => _remove(song.id),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

