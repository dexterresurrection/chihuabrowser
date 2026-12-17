//! Наши сервисы внутри окна Chihua (модули в левом меню): кабинет, почта и другие веб-сервисы открываются
//! дочерним WebView поверх области страницы — в том же окне, без новых окон. Между переключениями модуль
//! остаётся живым (скрывается, а не закрывается). Программы без веб-версии (мессенджер, соцсеть, кошелёк)
//! находятся на компьютере и запускаются отсюда же, иначе — ссылки на установку.
//!
//! У дочерних WebView нет доступа к командам Chihua: права (capabilities) выданы только окну "main".

use serde::{Deserialize, Serialize};
use tauri::{AppHandle, LogicalPosition, LogicalSize, Manager, Runtime, WebviewBuilder, WebviewUrl};

const PREFIX: &str = "svc-";
// Внутри модуля открываются только наши адреса; остальное — в обычном браузере системы
// (кабинеты обоих аккаунтов: Cloud VPN и Vice VPN — 0.27.3)
const INSIDE_HOSTS: [&str; 6] =
  ["cabinet.zjd.uk", "cabinet.0nn.us", "vice.zjd.uk", "vicecabinet.0nn.us", "mail.zjd.uk", "oauth.telegram.org"];

#[derive(Debug, Clone, Copy, Deserialize)]
pub struct Bounds {
  x: f64,
  y: f64,
  width: f64,
  height: f64,
}

fn label(id: &str) -> Result<String, String> {
  if id.is_empty() || id.len() > 32 || !id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
    return Err("неверный модуль".into());
  }
  Ok(format!("{PREFIX}{id}"))
}

fn inside(url: &tauri::Url) -> bool {
  match url.scheme() {
    "about" | "data" | "blob" => true,
    "https" => url.host_str().map(|h| INSIDE_HOSTS.contains(&h)).unwrap_or(false),
    _ => false,
  }
}

/// Кабинет в модуле: один раз кладём вход Chihua (refresh_token), если кабинет ещё не вошёл; метка не возвращает
/// вход после выхода из аккаунта в самом кабинете. Так же делают Cloud VPN для Windows и расширение. Токен — только
/// кабинету того аккаунта, которым вошли (Cloud VPN или Vice VPN).
fn seed_script(token: Option<String>, hosts: [&str; 2]) -> String {
  let Some(token) = token else { return String::new() };
  let hosts = serde_json::to_string(&hosts).unwrap_or_else(|_| "[]".into());
  use sha2::{Digest, Sha256};
  let sum = Sha256::digest(token.as_bytes());
  let mark = format!("cvpn_seed_chihua_{}", sum[..6].iter().map(|b| format!("{b:02x}")).collect::<String>());
  let tok = serde_json::to_string(&token).unwrap_or_default();
  let mark = serde_json::to_string(&mark).unwrap_or_default();
  format!(
    "(() => {{ if (!{hosts}.includes(location.hostname) || window.top !== window) return; \
     try {{ const m = {mark}; if (!localStorage.getItem(m)) {{ if (!localStorage.getItem('refresh_token')) localStorage.setItem('refresh_token', {tok}); localStorage.setItem(m, '1'); }} }} catch (e) {{}} }})();"
  )
}

fn hide_all<R: Runtime>(app: &AppHandle<R>, except: Option<&str>) {
  for (l, wv) in app.webviews() {
    if l.starts_with(PREFIX) && Some(l.as_str()) != except {
      let _ = wv.hide();
    }
  }
}

/// Показать модуль в прямоугольнике страницы (координаты CSS = логические пиксели окна).
#[tauri::command]
pub async fn service_view_show<R: Runtime>(app: AppHandle<R>, id: String, url: String, bounds: Bounds) -> Result<(), String> {
  let label = label(&id)?;
  let target = tauri::Url::parse(&url).map_err(|e| e.to_string())?;
  if !inside(&target) || target.scheme() != "https" {
    return Err("этот адрес не открывается внутри Chihua".into());
  }
  hide_all(&app, Some(&label));
  let pos = LogicalPosition::new(bounds.x, bounds.y);
  let size = LogicalSize::new(bounds.width.max(1.0), bounds.height.max(1.0));
  if let Some(wv) = app.get_webview(&label) {
    wv.set_position(pos).map_err(|e| e.to_string())?;
    wv.set_size(size).map_err(|e| e.to_string())?;
    wv.show().map_err(|e| e.to_string())?;
    return Ok(());
  }
  let window = app.get_window("main").ok_or("нет главного окна")?;
  let opener = app.clone();
  let builder = WebviewBuilder::new(&label, WebviewUrl::External(target))
    .initialization_script(&seed_script(crate::cloudvpn::session_refresh_token(), crate::cloudvpn::current_account().hosts))
    .on_navigation(move |u| {
      if inside(u) {
        return true;
      }
      // оплата, t.me, чужие сайты — в браузере системы
      if matches!(u.scheme(), "https" | "http" | "tg" | "mailto") {
        use tauri_plugin_opener::OpenerExt;
        let _ = opener.opener().open_url(u.as_str(), None::<&str>);
      }
      false
    });
  window.add_child(builder, pos, size).map_err(|e| e.to_string())?;
  Ok(())
}

/// Новый прямоугольник модуля (окно поменяло размер).
#[tauri::command]
pub async fn service_view_bounds<R: Runtime>(app: AppHandle<R>, id: String, bounds: Bounds) -> Result<(), String> {
  if let Some(wv) = app.get_webview(&label(&id)?) {
    wv.set_position(LogicalPosition::new(bounds.x, bounds.y)).map_err(|e| e.to_string())?;
    wv.set_size(LogicalSize::new(bounds.width.max(1.0), bounds.height.max(1.0))).map_err(|e| e.to_string())?;
  }
  Ok(())
}

/// Спрятать все модули (ушли на другую страницу или открылся диалог).
#[tauri::command]
pub async fn service_view_hide<R: Runtime>(app: AppHandle<R>) -> Result<(), String> {
  hide_all(&app, None);
  Ok(())
}

/// Сценарий смены темы в открытой странице модуля — как CvHostSkin.js набора дизайна: страница с cv-skins.js берёт
/// тему оформления целиком, иначе — базовую тему и праздник. Только известные имена (в строку сценария не попадёт чужое).
fn theme_script(theme: &str, season: Option<&str>, skin: Option<&str>) -> Result<String, String> {
  if !matches!(theme, "dark" | "ff7" | "light" | "vice-night" | "vice-day") {
    return Err("неизвестная тема".into());
  }
  let season = match season {
    None => None,
    Some(s @ ("xmas" | "none")) => Some(s),
    Some(_) => return Err("неизвестный праздник".into()),
  };
  const SKINS: [&str; 12] = [
    "vice-night",
    "vice-day",
    "vice-sunset",
    "vice-ocean",
    "vice-noir",
    "vice-tropics",
    "vice-xmas-night",
    "vice-xmas-day",
    "dark",
    "ff7",
    "xmas-night",
    "xmas-day",
  ];
  let skin = match skin {
    None => None,
    Some(id) if SKINS.contains(&id) => Some(id),
    Some(_) => return Err("неизвестная тема оформления".into()),
  };
  let base = match season {
    Some(x) => format!("(window.CvTheme&&CvTheme.follow('{theme}'),window.CvSeason&&CvSeason.follow('{x}'))"),
    None => format!("(window.CvTheme&&CvTheme.follow('{theme}'))"),
  };
  Ok(match skin {
    Some(id) => format!("window.CvSkins?CvSkins.follow('{id}'):{base}"),
    None => base,
  })
}

/// Тема программы — открытым модулям (наши страницы понимают CvTheme.follow / CvSeason.follow / CvSkins.follow;
/// чужого имени темы не передаём).
#[tauri::command]
pub async fn service_view_theme<R: Runtime>(
  app: AppHandle<R>,
  theme: String,
  season: Option<String>,
  skin: Option<String>,
) -> Result<(), String> {
  let js = theme_script(&theme, season.as_deref(), skin.as_deref())?;
  for (name, wv) in app.webviews() {
    if name.starts_with(PREFIX) {
      let _ = wv.eval(js.clone());
    }
  }
  Ok(())
}

/// Назад по истории модуля.
#[tauri::command]
pub async fn service_view_back<R: Runtime>(app: AppHandle<R>, id: String) -> Result<(), String> {
  if let Some(wv) = app.get_webview(&label(&id)?) {
    wv.eval("history.back()").map_err(|e| e.to_string())?;
  }
  Ok(())
}

/// Перезагрузить модуль или вернуть его на адрес url.
#[tauri::command]
pub async fn service_view_reload<R: Runtime>(app: AppHandle<R>, id: String, url: Option<String>) -> Result<(), String> {
  if let Some(wv) = app.get_webview(&label(&id)?) {
    match url.as_deref().map(tauri::Url::parse) {
      Some(Ok(u)) if inside(&u) => wv.navigate(u).map_err(|e| e.to_string())?,
      _ => wv.reload().map_err(|e| e.to_string())?,
    }
  }
  Ok(())
}

#[derive(Debug, Clone, Serialize)]
pub struct AppInfo {
  id: &'static str,
  name: &'static str,
  installed: bool,
  version: Option<String>,
  /// продукты downloads.json этой программы (Vice и Cloud) — окну «Все приложения» (cv-apps: «Открыть» вместо «Скачать»)
  products: &'static [&'static str],
}

/// Наша программа для Windows: id (как у модулей фронтенда), имя, ключ удаления в «Программах и компонентах», exe,
/// другое имя exe, обычные папки установки (обе линии), продукты downloads.json. Ключи, exe и папки — как у Vice VPN для
/// Windows 1.6.1 (internal/win/apps.go) и в установщиках программ (владелец 16.12.2026: Antidetect открывает всю линейку).
struct Known {
  id: &'static str,
  name: &'static str,
  key: &'static str,
  exe: &'static str,
  alt: &'static str,
  dirs: &'static [&'static str],
  products: &'static [&'static str],
}

const KNOWN: [Known; 12] = [
  Known { id: "vpn", name: "Cloud VPN", key: "CloudVPN", exe: "CloudVPN.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice VPN", "%ProgramFiles%\\Cloud VPN"], products: &["vice-vpn-win", "windows"] },
  Known { id: "messenger", name: "Cloud Messenger", key: "CloudMessenger", exe: "CloudMessenger.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Me", "%ProgramFiles%\\Cloud Messenger"], products: &["vice-messenger-win", "messenger-win"] },
  Known { id: "grinch", name: "Vice Grinch", key: "ViceGrinch", exe: "ViceGrinch.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Grinch", "%LOCALAPPDATA%\\Programs\\ViceGrinch"], products: &["vice-grinch-win"] },
  Known { id: "wallet", name: "Cloud Wallet", key: "CloudWallet", exe: "CloudWallet.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Wallet", "%ProgramFiles%\\Cloud Wallet"], products: &["vice-wallet", "wallet"] },
  Known { id: "talk", name: "Cloud Talk", key: "CloudTalk", exe: "CloudTalk.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Talk", "%ProgramFiles%\\Cloud Talk"], products: &["vice-talk-win", "talk-win"] },
  Known { id: "cloudbrowser", name: "Cloud Browser", key: "CloudBrowser", exe: "CloudBrowser.exe", alt: "",
    dirs: &["%LOCALAPPDATA%\\Programs\\CloudBrowser", "%ProgramFiles%\\Cloud Browser"], products: &["vice-browser", "cloudbrowser"] },
  Known { id: "torrent", name: "Cloud Torrent", key: "CloudTorrent", exe: "CloudTorrent.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Torrent", "%ProgramFiles%\\Cloud Torrent"], products: &["vice-torrent", "torrent"] },
  Known { id: "pass", name: "Cloud Pass", key: "CloudPass", exe: "CloudPass.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Pass", "%ProgramFiles%\\Cloud Pass"], products: &["vice-pass-win", "pass-win"] },
  Known { id: "zapret", name: "Cloud Zapret", key: "CloudZapret", exe: "CloudZapret.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Zapret DPI", "%ProgramFiles%\\Cloud Zapret"], products: &["vice-zapret", "zapret"] },
  Known { id: "ai", name: "Cloud AI", key: "CloudAI", exe: "CloudAI.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice AI", "%ProgramFiles%\\Cloud AI"], products: &["vice-ai-win", "ai-win"] },
  // архив (владелец 15.12.2026: Vibe — часть Vice Me), но у кого стоит — открыть можно
  Known { id: "social", name: "Cloud Social", key: "CloudSocial", exe: "CloudSocial.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Vibe", "%ProgramFiles%\\Cloud Social", "%LOCALAPPDATA%\\Programs\\CloudSocial"],
    products: &["vice-club-win", "social-win"] },
  Known { id: "mail", name: "Cloud Mail", key: "CloudMail", exe: "CloudMail.exe", alt: "",
    dirs: &["%ProgramFiles%\\Vice Mail", "%ProgramFiles%\\Cloud Mail"], products: &["vice-mail-win", "mail-win"] },
];

#[cfg(target_os = "windows")]
fn find(k: &Known) -> Option<(std::path::PathBuf, Option<String>)> {
  use winreg::enums::*;
  use winreg::RegKey;
  let exe_in = |dir: &std::path::Path| -> Option<std::path::PathBuf> {
    [k.exe, k.alt].iter().filter(|e| !e.is_empty()).map(|e| dir.join(e)).find(|p| p.is_file())
  };
  let path = format!("Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{}", k.key);
  let roots = [
    (HKEY_LOCAL_MACHINE, KEY_READ | KEY_WOW64_64KEY),
    (HKEY_LOCAL_MACHINE, KEY_READ | KEY_WOW64_32KEY),
    (HKEY_CURRENT_USER, KEY_READ),
  ];
  for (root, flags) in roots {
    let Ok(rk) = RegKey::predef(root).open_subkey_with_flags(&path, flags) else { continue };
    let icon: String = rk.get_value("DisplayIcon").unwrap_or_default();
    let loc: String = rk.get_value("InstallLocation").unwrap_or_default();
    let ver: Option<String> = rk.get_value("DisplayVersion").ok();
    let icon = icon.split(',').next().unwrap_or("").trim_matches(|c| c == '"' || c == ' ').to_string();
    let p = std::path::PathBuf::from(&icon);
    let named = p.file_name().map(|f| {
      let f = f.to_string_lossy();
      f.eq_ignore_ascii_case(k.exe) || (!k.alt.is_empty() && f.eq_ignore_ascii_case(k.alt))
    });
    if named == Some(true) && p.is_file() {
      return Some((p, ver));
    }
    let dir = if loc.is_empty() { p.parent().map(|d| d.to_path_buf()) } else { Some(std::path::PathBuf::from(loc.trim_matches('"'))) };
    if let Some(found) = dir.as_deref().and_then(exe_in) {
      return Some((found, ver));
    }
  }
  for d in k.dirs {
    let mut dir = d.to_string();
    for (var, val) in [("%ProgramFiles%", std::env::var("ProgramFiles").ok()), ("%LOCALAPPDATA%", std::env::var("LOCALAPPDATA").ok())] {
      if let Some(val) = val {
        dir = dir.replace(var, &val);
      }
    }
    if dir.contains('%') {
      continue;
    }
    if let Some(found) = exe_in(std::path::Path::new(&dir)) {
      return Some((found, None));
    }
  }
  None
}

#[cfg(not(target_os = "windows"))]
fn find(_k: &Known) -> Option<(std::path::PathBuf, Option<String>)> {
  None
}

/// Наши программы и установлены ли они на этом компьютере.
#[tauri::command]
pub async fn services_apps() -> Result<Vec<AppInfo>, String> {
  Ok(
    KNOWN
      .iter()
      .map(|k| {
        let found = find(k);
        AppInfo { id: k.id, name: k.name, installed: found.is_some(), version: found.and_then(|f| f.1), products: k.products }
      })
      .collect(),
  )
}

/// Запустить нашу программу (у всех один экземпляр: запущенная просто покажет окно).
#[tauri::command]
pub async fn services_open_app(id: String) -> Result<(), String> {
  let k = KNOWN.iter().find(|k| k.id == id).ok_or("неизвестная программа")?;
  let name = k.name;
  let (path, _) = find(k).ok_or_else(|| format!("{name} не установлен"))?;
  let mut cmd = std::process::Command::new(&path);
  if let Some(dir) = path.parent() {
    cmd.current_dir(dir);
  }
  cmd.spawn().map(|_| ()).map_err(|e| format!("{name}: {e}"))
}

/// Список загрузок (downloads.json: GitHub, РУ Зеркало, наш сервер) — для модулей без веб-версии.
#[tauri::command]
pub async fn services_downloads() -> Result<serde_json::Value, String> {
  let client = reqwest::Client::builder()
    .timeout(std::time::Duration::from_secs(20))
    .build()
    .map_err(|e| e.to_string())?;
  for base in ["https://cabinet.zjd.uk", "https://cabinet.0nn.us"] {
    let Ok(resp) = client.get(format!("{base}/app/downloads.json")).send().await else { continue };
    if !resp.status().is_success() {
      continue;
    }
    if let Ok(v) = resp.json::<serde_json::Value>().await {
      return Ok(v.get("products").cloned().unwrap_or(serde_json::Value::Null));
    }
  }
  Err("список загрузок недоступен".into())
}

#[cfg(test)]
mod look_tests {
  use super::{theme_script, KNOWN};

  #[test]
  fn lineup_known_programs() {
    // вся линейка Windows (владелец 15.12/16.12.2026), id без повторов, у каждой программы — продукт downloads.json
    let ids: Vec<&str> = KNOWN.iter().map(|k| k.id).collect();
    for want in ["vpn", "messenger", "grinch", "wallet", "talk", "cloudbrowser", "torrent", "pass", "zapret", "ai"] {
      assert!(ids.contains(&want), "{want}");
    }
    let mut uniq = ids.clone();
    uniq.sort();
    uniq.dedup();
    assert_eq!(uniq.len(), ids.len());
    assert!(KNOWN.iter().all(|k| !k.products.is_empty() && k.exe.ends_with(".exe")));
  }

  #[test]
  fn look_theme_script_for_modules() {
    assert_eq!(
      theme_script("vice-night", Some("none"), Some("vice-sunset")).unwrap(),
      "window.CvSkins?CvSkins.follow('vice-sunset'):(window.CvTheme&&CvTheme.follow('vice-night'),window.CvSeason&&CvSeason.follow('none'))"
    );
    assert_eq!(theme_script("ff7", None, None).unwrap(), "(window.CvTheme&&CvTheme.follow('ff7'))");
    assert!(theme_script("x');alert(1);('", None, None).is_err());
    assert!(theme_script("dark", Some("auto"), None).is_err());
    assert!(theme_script("dark", None, Some("tokyo-night")).is_err());
  }
}
