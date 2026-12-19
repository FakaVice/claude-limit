<div align="center">

<img src="docs/icono.png" width="128" alt="Icono de Claude Limit">

# Claude Limit

**Tu consumo de Claude, siempre a la vista: en la barra de menús y en el notch.**

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)
![Sin dependencias](https://img.shields.io/badge/dependencias-ninguna-d97757)

<img src="docs/notch.png" width="480" alt="Indicador en el notch y aviso de permiso">

</div>

## ✨ Qué hace

| | |
|---|---|
| 📊 **Límites del plan** | Porcentaje de la sesión de 5 horas y de la semana, con la hora de reinicio |
| 🔔 **Avisos en el notch** | Te avisa cuando Claude Code pide permiso, y puedes denegarlo desde ahí |
| 🔴 **Horario punta** | Un punto ámbar antes de que empiece y rojo mientras dura |
| 📈 **Historial** | Tokens de los últimos 30 días por día, modelo, proyecto y sesión |
| 🌗 **Claro y oscuro** | Sigue la apariencia del sistema |

## 📸 Capturas

<p align="center">
  <img src="docs/panel-claro.png" width="300" alt="Panel en modo claro">
  <img src="docs/panel-oscuro.png" width="300" alt="Panel en modo oscuro">
</p>

<p align="center">
  <img src="docs/resumen.png" width="48%" alt="Resumen">
  <img src="docs/historial.png" width="48%" alt="Historial">
</p>

<sub>Capturas con datos de ejemplo.</sub>

## 🚀 Instalación

Necesitas macOS 13 o posterior y las herramientas de línea de comandos de Xcode.

```bash
git clone https://github.com/FakaVice/claude-limit.git
cd claude-limit
sh build.sh
```

La app se compila, se instala en `~/Applications` y se abre.

### Conectar con Claude Code (opcional)

Para recibir los avisos y leer los límites desde Claude Code, añade esto a `~/.claude/settings.json`:

> Si ya tienes `statusLine` o `hooks`, no pegues el bloque encima: combínalo con lo tuyo. Claude Code solo admite una `statusLine`.

```json
{
  "statusLine": {
    "type": "command",
    "command": "python3 \"$HOME/Library/Application Support/ClaudeUsage/statusline.py\""
  },
  "hooks": {
    "Notification": [{ "hooks": [{ "type": "command", "command": "python3 \"$HOME/Library/Application Support/ClaudeUsage/notify.py\"" }] }],
    "PermissionRequest": [{ "hooks": [{ "type": "command", "command": "python3 \"$HOME/Library/Application Support/ClaudeUsage/notify.py\"" }] }]
  }
}
```

## 🔒 Privacidad

- El historial se calcula en tu Mac a partir de los registros de Claude Code.
- Si conectas tu cuenta, inicias sesión en una ventana de la app, que consulta tu consumo en `claude.ai`.
- Los avisos se guardan en tu Mac, ocultando las claves reconocibles, y la app conserva solo los últimos al arrancar.
- El aviso del notch **solo puede denegar** permisos, nunca aprobarlos.

> La consulta a `claude.ai` usa una API no documentada y puede dejar de funcionar sin aviso.

## 🌿 Ramas

| Rama | Uso |
|---|---|
| `main` | Producción: versión estable |
| `develop` | Desarrollo: aquí se trabaja y luego pasa a `main` |

---

<sub>Proyecto personal, no afiliado a Anthropic.</sub>
