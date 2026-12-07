// Instalador de QuietRadianes: lleva el programa dentro, lo saca a una carpeta temporal nueva
// y ejecuta interno\Instalar.ps1, que es quien instala (el mismo que usa Instalar.bat).
// No descarga nada de internet ni pide permisos de administrador.
#![windows_subsystem = "windows"]

use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};
use std::{env, fs};

macro_rules! incluir {
    ($($archivo:literal),+) => {
        &[$(($archivo, include_bytes!(concat!("../../interno/", $archivo)).as_slice())),+]
    };
}

const ARCHIVOS: &[(&str, &[u8])] = incluir!(
    "App.ps1",
    "Enviar.ps1",
    "Comun.ps1",
    "Instalar.ps1",
    "Actualizar.ps1",
    "Desinstalar.ps1",
    "version.txt",
    "icono.ico",
    "plantillas/dian.png",
    "plantillas/carpeta.png",
    "plantillas/aceptar.png",
    "plantillas/cancelar.png"
);

const SIN_VENTANA: u32 = 0x0800_0000; // CREATE_NO_WINDOW
const YA_AVISADO: i32 = 2; // Instalar.ps1 ya mostró el motivo

#[link(name = "user32")]
extern "system" {
    fn MessageBoxW(ventana: isize, texto: *const u16, titulo: *const u16, tipo: u32) -> i32;
}

fn avisar(texto: &str) {
    let ancho = |s: &str| s.encode_utf16().chain([0]).collect::<Vec<u16>>();
    let (texto, titulo) = (ancho(texto), ancho("QuietRadianes"));
    // MB_ICONERROR | MB_SETFOREGROUND
    unsafe { MessageBoxW(0, texto.as_ptr(), titulo.as_ptr(), 0x10 | 0x10000) };
}

fn sacar(carpeta: &Path) -> std::io::Result<()> {
    for (nombre, datos) in ARCHIVOS {
        let destino = carpeta.join(nombre.replace('/', "\\"));
        if let Some(padre) = destino.parent() {
            fs::create_dir_all(padre)?;
        }
        fs::write(destino, datos)?;
    }
    Ok(())
}

fn instalar(carpeta: &Path) -> Result<i32, String> {
    sacar(carpeta).map_err(|e| format!("No pude preparar los archivos: {e}"))?;
    let windows = env::var_os("SystemRoot").unwrap_or_else(|| "C:\\Windows".into());
    let powershell = PathBuf::from(windows).join("System32\\WindowsPowerShell\\v1.0\\powershell.exe");
    let estado = Command::new(powershell)
        .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
        .arg(carpeta.join("Instalar.ps1"))
        .arg("-Ventana")
        .args(env::args_os().skip(1))
        .creation_flags(SIN_VENTANA)
        .status()
        .map_err(|e| format!("No pude abrir Windows PowerShell: {e}"))?;
    Ok(estado.code().unwrap_or(-1))
}

fn main() {
    let instante = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let carpeta = env::temp_dir().join(format!(
        "quietradianes-instalar-{}-{instante}",
        std::process::id()
    ));
    // create_dir falla si ya existe: nunca se ejecuta algo que otro haya dejado ahí.
    let resultado = fs::create_dir(&carpeta)
        .map_err(|e| format!("No pude crear la carpeta temporal: {e}"))
        .and_then(|_| {
            let r = instalar(&carpeta);
            let _ = fs::remove_dir_all(&carpeta);
            r
        });
    let codigo = match resultado {
        Ok(0) => 0,
        Ok(YA_AVISADO) => 1,
        Ok(n) => {
            avisar(&format!(
                "Windows no dejó ejecutar la instalación (código {n}).\n\nPrueba con el ZIP y Instalar.bat."
            ));
            1
        }
        Err(motivo) => {
            avisar(&motivo);
            1
        }
    };
    std::process::exit(codigo);
}
