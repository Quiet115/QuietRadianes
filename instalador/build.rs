// Pone en el .exe el icono y los datos de version. El manifiesto "sin administrador" (asInvoker)
// ya lo agrega MinGW por su cuenta.
// Necesita windres (MinGW), el que acompana a la cadena GNU de Rust.
use std::{env, fs, path::PathBuf, process::Command};

fn main() {
    let raiz = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap()).join("..");
    let salida = PathBuf::from(env::var("OUT_DIR").unwrap());
    let ruta = |p: &PathBuf| p.display().to_string().replace('\\', "/");
    let version = fs::read_to_string(raiz.join("interno/version.txt")).unwrap();
    let version = version.trim();
    let mut numeros: Vec<&str> = version.split('.').collect();
    numeros.resize(4, "0");
    let comas = numeros.join(",");

    let rc = salida.join("recursos.rc");
    fs::write(
        &rc,
        format!(
            r#"1 ICON "{icono}"
1 VERSIONINFO
FILEVERSION {comas}
PRODUCTVERSION {comas}
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "040904B0"
    BEGIN
      VALUE "CompanyName", "Quiet115"
      VALUE "FileDescription", "Instalador de QuietRadianes"
      VALUE "FileVersion", "{version}"
      VALUE "OriginalFilename", "QuietRadianes-Instalar.exe"
      VALUE "ProductName", "QuietRadianes"
      VALUE "ProductVersion", "{version}"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x409, 1200
  END
END
"#,
            icono = ruta(&raiz.join("interno/icono.ico")),
        ),
    )
    .unwrap();

    let objeto = salida.join("recursos.o");
    let estado = Command::new("windres")
        .arg(&rc)
        .arg(&objeto)
        .status()
        .expect("no encuentro windres");
    assert!(estado.success(), "windres fallo");
    println!("cargo:rustc-link-arg-bins={}", objeto.display());
    println!("cargo:rerun-if-changed=../interno/version.txt");
    println!("cargo:rerun-if-changed=../interno/icono.ico");
}
