// Embeds the Orbit icon and Windows version information into orbit.exe.
fn main() {
    #[cfg(windows)]
    {
        let mut res = winresource::WindowsResource::new();
        res.set_icon("assets/orbit.ico");
        res.set("ProductName", "Orbit");
        res.set("FileDescription", "Orbit Browser");
        res.set("CompanyName", "Orbit");
        res.set("LegalCopyright", "Copyright (c) Orbit");
        res.set("OriginalFilename", "orbit.exe");
        if let Err(e) = res.compile() {
            println!("cargo:warning=could not embed Windows resources: {e}");
        }
    }
}
