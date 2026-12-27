#!/usr/bin/env bun
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { performance } from "node:perf_hooks";

const BIN = process.env.CLOT_BIN ?? process.env.BLOODGATE_BIN ?? "./build/clot";
const TARGET = process.argv[2] ?? ".";
const FILES_LIST = process.argv[3] ?? "";
const ROUNDS = Number(process.env.ROUNDS ?? "7");

if (!existsSync(BIN)) {
	console.error(`Binary not found: ${BIN}`);
	process.exit(2);
}

function runOnce(args: string[]): {
	wallMs: number;
	innerMs: number | null;
	files: number;
	bytes: number;
	findings: number;
	maxRssKb: number | null;
	userS: number | null;
	sysS: number | null;
} {
	const t0 = performance.now();
	const res = spawnSync("/usr/bin/time", ["-f", "__T__ user=%U sys=%S rss=%M", BIN, ...args], {
		encoding: "utf8",
		maxBuffer: 128 << 20,
	});
	const wallMs = +(performance.now() - t0).toFixed(2);
	if (res.status !== 0 && res.status !== 1) {
		throw new Error(`clot exited ${res.status}: ${res.stderr}`);
	}
	const tm = /__T__ user=([0-9.]+) sys=([0-9.]+) rss=(\d+)/.exec(res.stderr ?? "");
	let innerMs: number | null = null;
	let files = 0;
	let bytes = 0;
	let findings = 0;
	try {
		const j = JSON.parse(res.stdout);
		innerMs = typeof j.elapsed_ms === "number" ? +j.elapsed_ms.toFixed(2) : null;
		files = Number(j.files_scanned ?? 0);
		bytes = Number(j.bytes_scanned ?? 0);
		findings = Array.isArray(j.findings) ? j.findings.length : 0;
	} catch {}
	return {
		wallMs,
		innerMs,
		files,
		bytes,
		findings,
		userS: tm ? Number(tm[1]) : null,
		sysS: tm ? Number(tm[2]) : null,
		maxRssKb: tm ? Number(tm[3]) : null,
	};
}

function median(xs: number[]): number {
	const s = [...xs].sort((a, b) => a - b);
	return s[Math.floor(s.length / 2)]!;
}

function benchCase(name: string, args: string[]) {
	runOnce(args);
	const runs = Array.from({ length: ROUNDS }, () => runOnce(args));
	const walls = runs.map((r) => r.wallMs);
	const inners = runs.map((r) => r.innerMs ?? r.wallMs);
	const rss = runs.map((r) => r.maxRssKb ?? 0);
	const cpus = runs.map((r) => +(((r.userS ?? 0) + (r.sysS ?? 0))).toFixed(3));
	return {
		case: name,
		files: runs[0]!.files,
		mb: +(runs[0]!.bytes / 1048576).toFixed(2),
		findings: runs[0]!.findings,
		wall_p50_ms: +median(walls).toFixed(2),
		wall_min_ms: +Math.min(...walls).toFixed(2),
		inner_p50_ms: +median(inners).toFixed(2),
		cpu_p50_s: +median(cpus).toFixed(3),
		max_rss_mb: +(median(rss) / 1024).toFixed(2),
	};
}

const out = [
	benchCase("check_default_parallel", ["check", TARGET, "--format", "json"]),
	benchCase("check_duplication_parallel", ["check", TARGET, "--duplication", "--format", "json"]),
	benchCase("check_unused_exports_parallel", ["check", TARGET, "--unused-exports", "--format", "json"]),
	benchCase("check_deep_parallel", ["check", TARGET, "--deep", "--format", "json"]),
	benchCase("queue_hash_dry_run", ["queue", "enqueue", TARGET, "--dry-run", "--format", "json"]),
];
if (FILES_LIST) {
	out.push(benchCase("files_list_parallel", ["check", TARGET, "--files", FILES_LIST, "--format", "json"]));
}
console.log(JSON.stringify({ rounds: ROUNDS, target: TARGET, results: out }, null, 2));
