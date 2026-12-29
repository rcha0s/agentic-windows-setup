// Parse every tracked shell, Lua, JSON, TOML and YAML file. Runs none of them.
// Needs bash and luajit; a missing tool is an error, not a skip.
// PowerShell is parsed by the Windows job in .github/workflows/ci.yml.
import { extname, join } from "node:path";

const root = join(import.meta.dir, "..");

function run(...cmd: string[]) {
  const result = Bun.spawnSync(cmd, { cwd: root });
  if (result.exitCode !== 0) throw new Error(result.stderr.toString().trim());
  return result.stdout.toString();
}

const checks: Record<string, (file: string, text: string) => unknown> = {
  ".sh": (file) => run("bash", "-n", file),
  // loadfile compiles the file without executing it.
  ".lua": (file) => run("luajit", "-e", `assert(loadfile([[${file}]]))`),
  ".json": (_, text) => JSON.parse(text),
  ".toml": (_, text) => Bun.TOML.parse(text),
  ".yaml": (_, text) => Bun.YAML.parse(text),
  ".yml": (_, text) => Bun.YAML.parse(text),
};

const files = run("git", "ls-files", "-z").split("\0").filter((f) => extname(f) in checks);
if (files.length === 0) throw new Error("no files to check");

let failed = 0;
for (const file of files) {
  try {
    checks[extname(file)](file, await Bun.file(join(root, file)).text());
    console.log(`ok   ${file}`);
  } catch (error) {
    failed++;
    console.log(`FAIL ${file}: ${error}`);
  }
}

console.log(`${files.length} files checked, ${failed} failed`);
process.exit(failed ? 1 : 0);
