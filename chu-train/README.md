# CHU TRAIN — Android

Aplicación personal de entrenamiento y nutrición. Proyecto separado en la rama `chutrain/android-build`; no modifica la rama principal del proyecto original.

## Incluye
- Rutina de 7 días basada en la tabla de entrenamiento facilitada.
- Selección flexible del entrenamiento que toca ese día.
- Registro por serie de peso, repeticiones y RIR.
- Historial de sesiones y series.
- Registro de alimentos y macros diarios.
- Objetivos de calorías, proteína, carbohidratos y grasas.
- Exportación e importación de copia JSON.
- Almacenamiento local, sin cuenta ni servidor.

## Compilación
Requiere JDK 17, Android SDK (API 35) y Gradle 8.9:
```bash
cd chu-train
gradle assembleDebug
```
El APK de depuración se genera en `app/build/outputs/apk/debug/app-debug.apk`.

GitHub Actions compila automáticamente al hacer push a esta rama y publica el APK como artefacto de la ejecución.
