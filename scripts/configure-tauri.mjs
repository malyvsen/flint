import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const [tauriDir, identifier, packageName, description = ""] = process.argv.slice(2);
if (tauriDir === undefined || identifier === undefined || packageName === undefined) {
	throw new Error(
		"usage: configure-tauri.mjs <tauri-dir> <identifier> <package-name> [description]",
	);
}

configureTauri(join(tauriDir, "tauri.conf.json"), identifier);
configureCargo(join(tauriDir, "Cargo.toml"), packageName, description);
configureMain(join(tauriDir, "src/main.rs"), packageName);
configureLogging(tauriDir, packageName);
configureLib(join(tauriDir, "src/lib.rs"));
configureCapabilities(join(tauriDir, "capabilities/default.json"));

function configureTauri(path, identifier) {
	const config = JSON.parse(readFileSync(path, "utf8"));
	config.identifier = identifier;
	delete config.version;
	writeFileSync(path, `${JSON.stringify(config, null, "\t")}\n`);
}

function configureCargo(path, packageName, description) {
	const cargo = readFileSync(path, "utf8");
	const libName = rustIdentifier(`${packageName}_lib`);
	const configured = [
		[/^name = "app"$/m, `name = "${packageName}"`],
		[/^name = "app_lib"$/m, `name = "${libName}"`],
		[/^rust-version = "[^"]*"\n/m, ""],
	].reduce((source, [from, to]) => replaceOnce(source, from, to), cargo);
	const described = setDescription(configured, description);
	// `tauri init` seeds description/authors/license/repository placeholders the
	// user never chose; authors and the empty license/repository carry no user
	// input, so drop those lines rather than leaving them to clean up by hand.
	const cleaned = ["authors", "license", "repository"].reduce(
		(source, field) =>
			source.replace(new RegExp(`^${field}\\s*=.*(?:\\n|$)`, "m"), ""),
		described,
	);
	writeFileSync(path, ensureLoggingDependencies(cleaned));
}

function setDescription(cargo, description) {
	const line = `description = ${JSON.stringify(description)}`;
	const existing = /^description\s*=.*$/m;
	if (existing.test(cargo)) {
		return cargo.replace(existing, () => line);
	}
	return cargo.replace(/^name = "[^"]*"$/m, (name) => `${name}\n${line}`);
}

function ensureLoggingDependencies(cargo) {
	const missing = [
		["log", 'log = "0.4"'],
		["tauri-plugin-log", 'tauri-plugin-log = "2"'],
	].filter(([name]) => !new RegExp(`^${name}\\s*=`, "m").test(cargo));
	if (missing.length === 0) {
		return cargo;
	}
	const added = missing.map(([, line]) => line).join("\n");
	return replaceOnce(
		cargo,
		/^\[dependencies\]\n/m,
		`[dependencies]\n${added}\n`,
	);
}

function configureMain(path, packageName) {
	const main = readFileSync(path, "utf8");
	writeFileSync(
		path,
		replaceOnce(main, "app_lib::run()", `${rustIdentifier(`${packageName}_lib`)}::run()`),
	);
}

function configureLogging(tauriDir, packageName) {
	const reference = readFileSync(
		new URL("./tauri/logging.rs", import.meta.url),
		"utf8",
	);
	const logFile = packageName;
	const logLevelEnv = `${packageName.replaceAll(/[^A-Za-z0-9]/g, "_").toUpperCase()}_LOG`;
	const configured = reference
		.replaceAll("__LOG_FILE_NAME__", logFile)
		.replaceAll("__LOG_LEVEL_ENV__", logLevelEnv);
	writeFileSync(join(tauriDir, "src/logging.rs"), configured);
}

function configureLib(path) {
	const lib = [
		"mod logging;",
		"",
		"#[cfg_attr(mobile, tauri::mobile_entry_point)]",
		"pub fn run() {",
		"    tauri::Builder::default()",
		"        .plugin(logging::plugin())",
		"        .run(tauri::generate_context!())",
		'        .expect("error while building tauri application");',
		"}",
		"",
	].join("\n");
	writeFileSync(path, lib);
}

function configureCapabilities(path) {
	const capabilities = JSON.parse(readFileSync(path, "utf8"));
	if (!capabilities.permissions.includes("log:default")) {
		capabilities.permissions.push("log:default");
	}
	writeFileSync(path, `${JSON.stringify(capabilities, null, "\t")}\n`);
}

function rustIdentifier(value) {
	return value.replaceAll("-", "_");
}

function replaceOnce(source, from, to) {
	// NB: `from` must not contain capture groups; split() includes them in the result.
	if (source.split(from).length - 1 !== 1) {
		throw new Error(`expected exactly one ${from}`);
	}
	return source.replace(from, to);
}
