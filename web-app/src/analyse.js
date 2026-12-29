// Runs the Haskell analysis (hs/Main.hs), compiled to WebAssembly.
import { WASI, OpenFile, File } from "@bjorn3/browser_wasi_shim";

/** Compile once; every analysis then gets a fresh instance. */
export async function loadAnalyser(wasmBytes) {
  const module = await WebAssembly.compile(wasmBytes);
  return async function analyse(name, source) {
    const input = new TextEncoder().encode(name.replace(/[\r\n]/g, " ") + "\n" + source.replace(/\r\n?/g, "\n"));
    const stdout = new OpenFile(new File([]));
    const stderr = new OpenFile(new File([]));
    const wasi = new WASI(["aag-web"], [], [new OpenFile(new File(input)), stdout, stderr], { debug: false });
    const instance = await WebAssembly.instantiate(module, { wasi_snapshot_preview1: wasi.wasiImport });
    const code = wasi.start(instance);
    const text = (fd) => new TextDecoder().decode(fd.file.data);
    if (code !== 0) throw new Error(text(stderr) || `the analysis stopped with exit code ${code}`);
    return JSON.parse(text(stdout));
  };
}
