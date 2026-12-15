# STRA

STRA es un espacio musical privado para preparar repertorios, consultar canciones y desarrollar herramientas de análisis musical.

Aplicación Android desarrollada con Flutter y Supabase para consultar, compartir y organizar canciones cristianas.

## Funciones implementadas
- Registro, inicio y cierre de sesión con Supabase Auth.
- Catálogo de canciones aprobadas y búsqueda por título, artista y categoría.
- Ficha de canción con tonalidad, letra y acordes.
- Favoritos vinculados a la cuenta.
- Envío de canciones a revisión, con categoría, fuente, letra y acordes.
- Repertorios personales: crear, abrir, añadir y quitar canciones.
- Panel de moderación para cuentas con rol `moderator` o `admin`.
- Módulo STRA AI: carga privada de audio e historial de trabajos de análisis.
- Políticas RLS para separar los datos de cada usuario.

## STRA AI

El módulo permite importar archivos de audio o grabar desde el micrófono del móvil (MP3, WAV, M4A, AAC, FLAC y OGG; máximo 40 MB) a Storage y crear trabajos de análisis asociados al usuario. La Edge Function `analyze-song` crea una URL temporal firmada y llama al proveedor de inferencia configurado. La app no muestra resultados ficticios y nunca expone claves de proveedor en Flutter.

Para activar la transcripción real, configura en Supabase Edge Function Secrets `STRA_AI_PROVIDER_URL` y `STRA_AI_PROVIDER_KEY`. El endpoint debe aceptar `POST` JSON con `analysis_id`, `audio_url`, `filename`, `mime_type` y `requested_outputs`, y devolver un objeto JSON con los campos que pueda producir (`key`, `bpm`, `time_signature`, `chords`, `structure`, `instrument_stems`, `guitar_tab`, `bass_tab`, `piano_notation`, `musicxml`, `midi`). Si no se configuran estas credenciales, el trabajo permanece en cola. El adaptador de servidor está en `supabase/functions/analyze-song/index.ts`.

## Configuración de Supabase

1. Abre el proyecto correcto en Supabase.
2. Entra en **SQL Editor**.
3. Ejecuta el contenido completo de `supabase/schema.sql`.
4. En **Authentication → URL Configuration**, configura los enlaces permitidos si vas a usar confirmación de correo o recuperación de contraseña.
5. En **Authentication → Providers → Email**, decide si exigirás confirmación de correo. Si está activada, el usuario debe confirmar su dirección antes de iniciar sesión.
6. Para designar a un moderador, ejecuta desde SQL Editor (sustituye el correo):
   ```sql
   update public.profiles p
   set role = 'admin'
   from auth.users u
   where p.id = u.id and u.email = 'tu-correo@ejemplo.com';
   ```
   El rol no se puede asignar desde la app móvil.

## Ejecutar en desarrollo

```bash
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://TU-PROYECTO.supabase.co --dart-define=SUPABASE_ANON_KEY=TU_CLAVE_PUBLICA
```

La clave publicable (publishable/anon) puede incluirse en el cliente móvil porque RLS protege los datos. **Nunca incluyas una clave `service_role` o `sb_secret` en Flutter, GitHub ni en el APK.** Si una clave secreta se ha compartido, revócala y genera otra desde Supabase.

## Compilar APK Release

```bash
flutter build apk --release --dart-define=SUPABASE_URL=https://TU-PROYECTO.supabase.co --dart-define=SUPABASE_ANON_KEY=TU_CLAVE_PUBLICA
```

El workflow de GitHub Actions ejecuta análisis, pruebas y compilación Android en cada cambio de `main`. El APK se publica como artefacto y, en pushes a `main`, como Release.

## Antes de publicar

- Ejecutar el SQL en el proyecto Supabase real.
- Comprobar registro, confirmación de correo e inicio de sesión en un dispositivo.
- Probar lectura del catálogo, favoritos, creación de repertorios y aportaciones.
- Asignar al menos una cuenta de moderación desde SQL Editor.
- Verificar que la política RLS bloquea lecturas y escrituras de otros usuarios.
- Configurar la firma de Android para una distribución pública en Play Store.
