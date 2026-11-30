#!/usr/bin/env node
// 本地開發入口：守護式重建加靜態服務，一條命令看得到完整站。
//
// 它做三件事：
//   1. 首次構建，判斷要不要重新打包 Vue 頁面。
//   2. 監聽源檔變動，按變動類型只重跑必要的那幾步。
//   3. 起靜態服務器送出 dist/，帶副檔名的檔案優先從 public/ 讀。
//
// 為甚麼帶副檔名的檔案優先從 public/ 讀：
// vite build 本來就是原樣複製 public/ 進 dist/，故開發時不必每改一次 CSS
// 或換一次 PDF 就重新打包四秒。頁面與 bundle 仍只從 dist/ 讀。
//
// 用法：node tools/dev.mjs [port]，預設 4173。
// 只管開發，不做型別檢查；型別檢查歸 npm run build。

import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { readFile, readdir, stat, writeFile } from "node:fs/promises";
import { existsSync, watch, watchFile } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const distDir = path.join(root, "dist");
const publicDir = path.join(root, "public");
const stampPath = path.join(distDir, ".vite-stamp");
const port = Number(process.argv[2] ?? 4173);

const viteBin = path.join(root, "node_modules", "vite", "bin", "vite.js");
const buildSite = path.join(root, "tools", "build-site.mjs");
const checkSite = path.join(root, "tools", "check-site.mjs");

const DEBOUNCE = 250;
const watchers = [];

// ── 子進程 ──────────────────────────────────────────────────

function run(command, args) {
	return new Promise((resolve, reject) => {
		const child = spawn(command, args, { cwd: root, stdio: "inherit" });
		child.on("error", reject);
		child.on("exit", (code, signal) => {
			if (code === 0) {
				resolve();
				return;
			}
			reject(new Error(`${path.basename(args[0] ?? command)} 退出碼 ${code ?? signal}`));
		});
	});
}

async function newestMtime(targets) {
	let newest = 0;
	for (const target of targets) {
		newest = Math.max(newest, await newestOf(target));
	}
	return newest;
}

async function newestOf(target) {
	try {
		const info = await stat(target);
		if (info.isFile()) {
			return info.mtimeMs;
		}
		if (!info.isDirectory()) {
			return 0;
		}
		let newest = 0;
		for (const entry of await readdir(target, { withFileTypes: true })) {
			newest = Math.max(newest, await newestOf(path.join(target, entry.name)));
		}
		return newest;
	}
	catch {
		return 0;
	}
}

async function needsViteBuild() {
	if (!existsSync(path.join(distDir, "index.html")) || !existsSync(path.join(distDir, "bundle"))) {
		return true;
	}
	let stamp = 0;
	try {
		stamp = (await stat(stampPath)).mtimeMs;
	}
	catch {
		return true;
	}
	const newest = await newestMtime([
		path.join(root, "src"),
		path.join(root, "clean-disk"),
		path.join(root, "vite.config.ts"),
		path.join(root, "package.json"),
	]);
	return newest > stamp;
}

// ── 重建 ────────────────────────────────────────────────────

async function build(kind) {
	if (kind === "full") {
		console.log("dev: 重新打包 Vue 頁面，之後重建全站");
		await run(process.execPath, [viteBin, "build"]);
		// vite build 會清空 dist/，故時間戳要在打包之後寫。
		await writeFile(stampPath, String(Date.now()), "utf8");
	}
	else {
		console.log("dev: 重建靜態頁");
	}
	await run(process.execPath, [buildSite]);
	await run(process.execPath, [checkSite]);
}

let pending = null;
let running = false;
let timer = null;

function mark(kind) {
	pending = (kind === "full" || pending === "full") ? "full" : "pages";
	if (!timer && !running) {
		timer = setTimeout(runQueue, DEBOUNCE);
	}
}

async function runQueue() {
	timer = null;
	if (running) {
		return;
	}
	running = true;
	try {
		while (pending) {
			const kind = pending;
			pending = null;
			try {
				await build(kind);
			}
			catch (error) {
				console.error(`dev: 重建失敗，dist/ 保持上一次成功的狀態：${error.message}`);
			}
		}
	}
	finally {
		running = false;
	}
	if (pending && !timer) {
		timer = setTimeout(runQueue, DEBOUNCE);
	}
}

// ── 監聽 ────────────────────────────────────────────────────

function watchDir(target, kind, label) {
	try {
		const watcher = watch(target, { recursive: true }, (event, filename) => {
			if (filename && /(^|[\\/])\.|~$|\.swp$/.test(filename)) {
				return;
			}
			console.log(`dev: 察覺 ${label} 有變動`);
			mark(kind);
		});
		watchers.push(watcher);
	}
	catch (error) {
		console.warn(`dev: 無法監聽 ${label}：${error.message}`);
	}
}

function watchOne(file, kind, label) {
	if (!existsSync(file)) {
		return;
	}
	watchFile(file, { interval: 400 }, () => {
		console.log(`dev: 察覺 ${label} 有變動`);
		mark(kind);
	});
}

// ── 靜態服務 ────────────────────────────────────────────────

const types = {
	".html": "text/html; charset=utf-8",
	".css": "text/css; charset=utf-8",
	".js": "text/javascript; charset=utf-8",
	".mjs": "text/javascript; charset=utf-8",
	".json": "application/json; charset=utf-8",
	".svg": "image/svg+xml",
	".png": "image/png",
	".jpg": "image/jpeg",
	".jpeg": "image/jpeg",
	".webp": "image/webp",
	".ico": "image/x-icon",
	".pdf": "application/pdf",
	".xml": "application/xml; charset=utf-8",
	".txt": "text/plain; charset=utf-8",
	".typ": "text/plain; charset=utf-8",
	".md": "text/plain; charset=utf-8",
	".woff2": "font/woff2",
};

function inside(base, candidate) {
	const relative = path.relative(base, candidate);
	return relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative));
}

async function isFile(target) {
	try {
		return (await stat(target)).isFile();
	}
	catch {
		return false;
	}
}

async function resolveRequest(urlPath) {
	let clean = urlPath ?? "/";
	try {
		clean = decodeURIComponent(clean.split("?")[0].split("#")[0]);
	}
	catch {
		return null;
	}
	clean = clean.replace(/^[/\\]+/, "");
	const hasExtension = path.extname(clean) !== "";
	const fromPublic = path.join(publicDir, clean);
	const fromDist = path.join(distDir, clean);
	// 帶副檔名的檔案優先取 public/，頁面（無副檔名或目錄）優先取 dist/。
	const candidates = hasExtension
		? [fromPublic, fromDist]
		: [path.join(fromDist, "index.html"), fromDist, path.join(fromPublic, "index.html")];
	for (const candidate of candidates) {
		if ((inside(publicDir, candidate) || inside(distDir, candidate)) && await isFile(candidate)) {
			return candidate;
		}
	}
	return null;
}

function startServer() {
	const server = createServer(async (request, response) => {
		let file = await resolveRequest(request.url ?? "/");
		let status = 200;
		if (!file) {
			file = path.join(distDir, "404.html");
			status = 404;
		}
		try {
			const data = await readFile(file);
			response.statusCode = status;
			response.setHeader("content-type", types[path.extname(file).toLowerCase()] ?? "application/octet-stream");
			response.setHeader("cache-control", "no-store");
			response.end(data);
		}
		catch {
			response.statusCode = 404;
			response.end("not found");
		}
	});
	server.on("error", (error) => {
		console.error(`dev: 服務器啓動失敗：${error.message}`);
		process.exit(1);
	});
	server.listen(port, "127.0.0.1", () => {
		console.log(`dev: http://127.0.0.1:${port}/`);
	});
	return server;
}

// ── 進程 ────────────────────────────────────────────────────

async function main() {
	const firstKind = await needsViteBuild() ? "full" : "pages";
	try {
		await build(firstKind);
	}
	catch (error) {
		console.error(`dev: 首次構建失敗：${error.message}`);
		if (!existsSync(path.join(distDir, "index.html"))) {
			process.exit(1);
		}
	}

	const server = startServer();

	watchDir(path.join(root, "src"), "full", "src/");
	watchDir(path.join(root, "clean-disk"), "full", "clean-disk/");
	watchDir(path.join(publicDir, "articles"), "pages", "public/articles/");
	watchOne(path.join(root, "site.config.mjs"), "pages", "site.config.mjs");
	watchOne(path.join(root, "articles.meta.json"), "pages", "articles.meta.json");
	watchOne(path.join(root, "vite.config.ts"), "full", "vite.config.ts");
	watchOne(path.join(root, "package.json"), "full", "package.json");

	const stop = () => {
		for (const watcher of watchers) {
			watcher.close();
		}
		server.close();
		process.exit(0);
	};
	process.on("SIGINT", stop);
	process.on("SIGTERM", stop);

	console.log("dev: 監聽中，改源檔會自動重建；按 Ctrl+C 結束。");
}

await main();
