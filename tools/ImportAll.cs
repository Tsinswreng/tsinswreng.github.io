// 全量匯入：掃描 Mvn 發布根下帶 manifest 的項目，逐個調 ImportMvnPublish。
// Mvn 對本站無感知；「知道對方」的方向固定爲消費方（本站）知道生產方（Mvn）。
// dotnet run tools/ImportAll.cs [PublishArticlesRoot]
//   無參時默認取並列倉庫的 ../_Mvn/_Publish/articles（相對網站根，非 cwd）。
// 匯入按 slug 整體替換 public/articles/<slug>/，站上既有而本次未匯的 slug 不動。
// 運行形態為 .NET 10+ file-based app；AOT 發布用不到，關掉以免 restore 報 NU1903。
#:package Tsinswreng.CsSh@0.3.0-alpha
#:property PublishAot=false

using System;
using System.IO;
using System.Linq;
using System.Threading;
using Tsinswreng.CsSh;
using static Tsinswreng.CsSh.ShGlobal;
using CT = System.Threading.CancellationToken;

var Config = new ImportAllConfig();
var Ct = CT.None;
// CsxDir() 在 file-based app 實際回傳 cwd，不是入口腳本目錄；用 CallerFilePath 自錨定。
string? EntryPath([System.Runtime.CompilerServices.CallerFilePath] string? Me = null) => Me;
var ScriptDir = FullPath(Path.GetDirectoryName(Path.GetFullPath(EntryPath()!))!);

// 站根＝本腳本上一級；一切路徑從腳本位置錨定，不依賴 cwd。
var SiteRoot = FullPath(ScriptDir / Config.ParentDirectoryName);
var PublishArticles = args.Length > 0
	? FullPath(args[0])
	: FullPath(SiteRoot / Config.MvnPublishArticlesPath);
if (!IsDir(PublishArticles)) {
	await Write(Stderr, $"publish articles root not found: {PublishArticles}{Environment.NewLine}", Ct);
	return 2;
}

// 只認帶 manifest.json 的目錄；發布根裏的公共件（如 articles/_Common.typ）自然被略過。
var Projects = LsDir(PublishArticles)
	.Select(Dir => Dir / Config.ManifestFileName)
	.Where(ManifestPath => IsFile(ManifestPath))
	.OrderBy(ManifestPath => ManifestPath.Value, StringComparer.Ordinal)
	.ToArray();
if (Projects.Length == 0) {
	await Write(Stderr, $"no project manifests under: {PublishArticles}{Environment.NewLine}", Ct);
	return 2;
}

var Importer = ScriptDir / Config.ImporterFileName;
var Failed = 0;
foreach (var ManifestPath in Projects) {
	var Name = BaseName(DirName(ManifestPath)).Value;
	// 逐項串行：catalog.json 是讀改寫，並行會互相覆蓋。
	// TryExe 令單項失敗不炸整輪；子進程的 stdout/stderr 原樣透傳到本控制檯。
	// --file 顯式指定 file-based app，繞開 cwd 恰有項目檔時的歧義；-- 後是腳本參數。
	var Result = await TryExe(Config.DotNetExecutable, [..Config.ImporterRunPrefix, Importer.Value, "--", ManifestPath.Value], Ct);
	if (Result.ExitCode == 0) {
		await Echo($"[ok]   {Name}", Ct);
	} else {
		Failed++;
		await Write(Stderr, $"[fail] {Name}: importer exited {Result.ExitCode}{Environment.NewLine}", Ct);
	}
}
await Echo($"{Projects.Length - Failed}/{Projects.Length} imported from {PublishArticles}", Ct);
return Failed == 0 ? 0 : 1;

sealed class ImportAllConfig {
	public string ParentDirectoryName { get; } = "..";
	// 網站根下的相對路徑，指向並列的 Mvn 倉庫發布根；兩倉搬遷時只改這裏。
	public string MvnPublishArticlesPath { get; } = "../_Mvn/_Publish/articles";
	public string ImporterFileName { get; } = "ImportMvnPublish.cs";
	public string ManifestFileName { get; } = "manifest.json";
	public string DotNetExecutable { get; } = "dotnet";
	// 以 file-based app 形態跑匯入器的固定前綴參數（dotnet run --file <腳本> -- <manifest>）。
	public string[] ImporterRunPrefix { get; } = ["run", "--file"];
}
