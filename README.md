# Alabanza Music

Aplicación móvil cristiana desarrollada con Flutter y preparada para Supabase.

## Incluye
- Interfaz inicial para Android.
- Inicio, búsqueda, fichas de canciones, aportaciones y perfil.
- Canciones de demostración (todavía no son un catálogo conectado).
- Esquema inicial de base de datos en `supabase/schema.sql`.
- Aportaciones diseñadas para quedar pendientes de moderación.

## Ejecutar
En GitHub Codespaces, con Flutter instalado:
```bash
flutter pub get
flutter run
```

## Supabase
Ejecuta `supabase/schema.sql` en el SQL Editor de tu proyecto Supabase. Configura la app con:
```bash
flutter run --dart-define=SUPABASE_URL=TU_URL --dart-define=SUPABASE_ANON_KEY=TU_CLAVE_PUBLICA
```
No incluyas nunca la clave `service_role` en la aplicación.
