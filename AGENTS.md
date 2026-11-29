# Instrucciones para agentes

- Esta carpeta completa es el plugin; `plugin.toml` debe permanecer en su raíz. No agregues credenciales, rutas personales, datos del autor ni memorias.
- Antes de instalar, confirmá SO, versión de Rune y destino real de plugins en la documentación o con la persona. Solo para Windows, la ruta documentada es `%APPDATA%\rune-opencode\plugins-override\engram-memory-rune\`. En otro SO no adivines: pedí o verificá la ruta.
- No sobrescribas una instalación existente sin autorización. Copiá la carpeta completa y pedí a la persona reiniciar y aprobar **Enable plugin**; nunca autoapruebes trust ni modifiques la configuración de confianza.
- Ejecutá `node tests/stub-test.cjs` y el arnés `node tests/headless.cjs` según README con un ejecutable Rune dev y fixture sintético explícitos. Usá solo el stub, raíces temporales aisladas y `--plugin-dir`; nunca apuntes pruebas a Engram real, a una base real ni a plugins instalados.
- No publiques contenido de memorias ni salidas sensibles. Reportá pruebas ejecutadas y límites. Si el fixture o la API no están disponibles, informá el bloqueo sin inventar resultados.
- La configuración se edita localmente en `config.luau`. `env` amplía el entorno heredado; no agregues secretos ni fuerces una selección de proyecto sin pedirla.
- El plugin solo usa `mem_search` y `mem_get_observation`. El detalle por ID no es una barrera de autorización entre proyectos; no prometas aislamiento de seguridad.
