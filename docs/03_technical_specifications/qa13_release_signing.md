# Firma y verificación de distribuciones

- **ID:** DOC-QA-2026-013
- **Estado:** Review
- **Fecha de creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Global
- **Autor / Revisor:** Mantenedor de Tunner

## 1. Resumen ejecutivo
La publicación de Linux y Android debe producir artefactos verificables con claves de distribución administradas por el mantenedor.

## 2. Contexto y fundamento
### 2.1 Problema
La compilación Android usa una clave de depuración y los paquetes Linux carecen de firma.
### 2.2 Fundamento
La firma Android identifica al firmante del APK o AAB. Las firmas GPG separadas permiten verificar integridad y procedencia de los paquetes Linux mediante una clave pública confiable.

## 3. Especificación
- REQ-01: La publicación exige credenciales de distribución y valida las firmas.
- REQ-02: Generar APK y AAB con el certificado esperado.
- REQ-03: Generar AppImage y DEB Linux y firmas separadas.
- Bordes: si faltan credenciales o falla una verificación, impedir la publicación.

## 4. Diseño
### 4.1 Dominio
Sin cambios.
### 4.2 Infraestructura
El workflow usa secretos de GitHub y claves temporales. Los hashes de herramientas externas se fijan en el script.
### 4.3 Presentación
Sin cambios.

## 5. Rendimiento
La firma ocurre durante la publicación y no afecta la ejecución de la aplicación.

## 6. Validación
Probar empaquetado y firmas con claves efímeras. La validación final requiere credenciales de distribución reales.

## 7. Referencias
- Android Studio: documentación de firma de aplicaciones.
- AppImage: appimagetool 1.9.1 y runtime 20251108.

## 8. Configuración de distribución

Configurar en GitHub Actions los secretos `TUNNER_ANDROID_KEYSTORE_BASE64`,
`TUNNER_ANDROID_STORE_PASSWORD`, `TUNNER_ANDROID_KEY_ALIAS`,
`TUNNER_ANDROID_KEY_PASSWORD`, `TUNNER_GPG_PRIVATE_KEY` y, si corresponde,
`TUNNER_GPG_PASSPHRASE`. Configurar las variables públicas
`TUNNER_ANDROID_CERT_SHA256` y `TUNNER_GPG_FINGERPRINT` con las huellas
obtenidas de las claves autorizadas. Conservar las claves privadas fuera del
repositorio. Distribuir las huellas por un canal confiable para verificar la
clave pública publicada junto a los paquetes.

Los archivos `.asc` son firmas separadas verificables con
`gpg --verify archivo.asc archivo`. La compilación local ordinaria conserva
la firma de depuración para desarrollo; la publicación exige la firma de
distribución y compara la huella del certificado de APK y AAB.

AppImage se genera para x86_64 a partir del bundle Flutter. Las bibliotecas
de sistema de Flutter y del entorno de audio siguen siendo requisitos del
sistema anfitrión. Se fijan los SHA256 de appimagetool 1.9.1 y del runtime
20251108 en el script de empaquetado.
