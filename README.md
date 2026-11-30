# /memory para OpenCode Rune

Plugin independiente de lectura de [Engram](https://github.com/Gentleman-Programming/engram): abre `/memory` o `/memory palabras` en una sesión para buscar y consultar observaciones. Permite abrir un resultado y copiar su contenido. La interfaz está disponible en español e inglés.

## Repos de la familia

| Superficie | Perfiles de agentes | Memoria (Engram) | Datos de agentes |
|---|---|---|---|
| OpenCode Rune (app) | [opencode-rune-team-profiles](https://github.com/Thiago-P05/opencode-rune-team-profiles) | [opencode-rune-engram-memory](https://github.com/Thiago-P05/opencode-rune-engram-memory) | — |
| OpenCode terminal (CLI/TUI) | [opencode-team-profiles](https://github.com/Thiago-P05/opencode-team-profiles) | [opencode-engram-memory](https://github.com/Thiago-P05/opencode-engram-memory) | [opencode-agent-definitions](https://github.com/Thiago-P05/opencode-agent-definitions) |

Cada plugin es independiente: instalá solo el de la superficie que uses.


## Capturas

| Búsqueda | Detalle |
|---|---|
| ![Lista de memorias del proyecto](docs/images/memory-list.png) | ![Detalle de una memoria](docs/images/memory-detail.png) |

## Requisitos

- OpenCode Rune con soporte de plugins y contrato **1.13**; probado con Rune dev en Windows.
- Engram oficial instalado y accesible como ejecutable `engram`, con el subcomando MCP stdio `engram mcp` disponible y acceso a su almacenamiento. El plugin inicia un proceso por consulta; no requiere que un servidor HTTP esté previamente levantado.
- Una sesión o borrador abierto dentro de un proyecto accesible desde la máquina donde corre Rune.

## Instalación manual (Windows)

1. Copiá **toda esta carpeta**, con `plugin.toml` en su raíz, a `%APPDATA%\rune-opencode\plugins-override\engram-memory-rune\`.
2. Reiniciá Rune. Revisá el aviso y aceptá **Enable plugin** si confiás en el código. No se aprueba automáticamente.
3. Abrí un proyecto y ejecutá `/memory`. Si el ejecutable no está en el PATH de Rune, configurá `program` como se indica abajo.

Esta ruta de instalación corresponde a Windows. Para otros sistemas o distribuciones de Rune, consultá la documentación de esa instalación: no suponemos una ruta universal.

## Configuración

Editá `config.luau` en la copia instalada y reiniciá Rune:

```luau
return {
    program = "engram",
    args = { "mcp" },
    env = {} :: { [string]: string },
}
```

`program` es un nombre en PATH o ruta al ejecutable; `args` son argumentos separados, no una línea de shell. Opcionalmente, `args = { "mcp", "--project", "nombre" }` fija un proyecto o `env = { ENGRAM_PROJECT = "nombre" }` configura la variable del proceso. La versión de Engram debe admitir la opción elegida. Las variables se agregan al entorno heredado de Rune; un `ENGRAM_PROJECT` ya heredado también puede sobrescribir la detección por carpeta. No guardes secretos en el repositorio. La ruta de trabajo del proceso es la carpeta activa del proyecto en Rune.

## Alcance y privacidad

- El plugin solo invoca `mem_search` y `mem_get_observation`: no captura conversaciones, no guarda ni modifica memorias. No muestra stdout/stderr crudos de errores.
- La búsqueda se limita al proyecto resuelto por Engram: prioridad de `--project`, `ENGRAM_PROJECT` y detección por carpeta. Un override puede seleccionar otro proyecto. Los detalles se piden únicamente para IDs que la búsqueda devolvió; Engram no filtra necesariamente una consulta por ID según su propietario. Esto **no** es un límite de seguridad entre proyectos.
- Las consultas y resultados se envían al proceso configurado y permanecen en memoria de la interfaz hasta cerrar o actualizar el diálogo. El botón Copiar usa el portapapeles del sistema. Confiá en el ejecutable y en su configuración: Engram puede administrar su propia base y, si lo configuraste, sincronizarla. El plugin no controla esos efectos internos.
- La lista devuelve como máximo 20 resultados. Sin búsqueda usa una heurística de términos cortos para las memorias recientes; depende del comportamiento de búsqueda de la versión de Engram y no garantiza enumerar todas las observaciones.
- Un proyecto desconocido se muestra vacío; una resolución ambigua, respuestas inesperadas o fallos de inicio/tiempo de espera ofrecen un error o reintento. En sesiones remotas, la carpeta debe existir en la máquina que ejecuta el proceso. No se exponen diagnósticos crudos.

## Pruebas aisladas

Node.js es necesario solo para las pruebas. El stub no abre Engram ni memorias reales:

```powershell
node tests/stub-test.cjs
$env:RUNE_EXE = "$env:LOCALAPPDATA\Programs\OpenCode Rune\opencode-desktop.exe"
$env:RUNE_FIXTURE = "RUTA_A_UN_FIXTURE_DE_RUNE_DEV\fixture.json"
node tests/headless.cjs
```

El fixture de desarrollo debe contener el proyecto sintético `/Users/demo/code/lumen`; el arnés lo reemplaza por una carpeta temporal. No se distribuye aquí. El arnés copia el plugin a una carpeta temporal, aísla `RUNE_DIRS_ROOT`, `TEMP` y `TMP`, usa `--plugin-dir` y ejecuta el stub con Node. Instrumenta únicamente esa copia para demostrar que se pulsó el reintento. No instala ni habilita plugins en el perfil real. Las pruebas headless requieren una build de Rune con las opciones dev indicadas; no prueban compatibilidad con todas las versiones ni con Engram real.

## Desinstalar

Cerrá Rune y borrá la carpeta instalada del plugin; reiniciá Rune. No borra las memorias de Engram. Para revertir una copia de desarrollo no instalada, eliminá esa carpeta.

## Licencia y marcas

MIT; ver [LICENSE](LICENSE) y [NOTICE](NOTICE). Engram™ es marca de Alan Buscaglia. Este proyecto no implica afiliación ni respaldo.
