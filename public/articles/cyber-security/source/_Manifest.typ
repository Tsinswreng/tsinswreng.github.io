#metadata((
	_Schema: "2",
	Slug: "cyber-security",

	// 源目錄。單位是目錄，一條等於一棵源碼樹。
	SrcDirs: (
		(
			// 目錄位置。正文早在 2026-09 就按語言收進 zh-Hant/ 了，
			// 舊 manifest 卻仍寫成項目根下的檔名，故 check 一直報
			// "source document does not exist: hvv-attack.typ"。
			Path: "zh-Hant",

			// 這棵樹的語言。獨立宣告，不從 Path 推。
			Lang: "zh-Hant",

			// 每個元素都是獨立的編譯入口。
			// 目前只列網站已發布的兩篇；拆篇系列的
			// recon／internal-ad／web-exploit／privilege-escalation
			// 與 zh-Hant/index.typ 尚未列入，要不要發布另行決定。
			Docs: (
				(File: "hvv-attack.typ"),
				(File: "credentials.typ"),
			),

			// 主入口。構建不校驗它，只原樣帶進發布索引。
			EntryPoint: "hvv-attack.typ",
		),
	),
	// 生成目錄。獨立一個區塊，源那一塊不必知道它存在。
	// 形狀沿用 GeneratedDocs：產出條目加具名生成器加自由選項包。
	GeneratedDirs: (
		(
			// 生成出來的目錄，產物落在 _Publish/skill-elucidate/zh-Hans/。
			Path: "zh-Hans",

			// 生成結果的語言。同樣獨立宣告。
			Lang: "zh-Hans",

			// 用哪個生成器。加新生成方式只加名字，不改格式。
			Generator: "OpenCC",

			// 該生成器的選項包。
			GeneratorOptions: (
				// 來源目錄。目錄對目錄，不是文件對文件。
				From: "zh-Hant",

				// 轉換方向，t2s 是繁體轉簡體。
				Mode: "t2s",

				// 要轉換的檔，相對來源樹根，* 不跨目錄，**/ 匹配零層或多層目錄。
				// 所以這一條同時包含頂層的 index.typ 與子目錄的
				// tsinswreng-elucidate/Body.typ；只寫 *.typ 會漏掉後者。
				// 構建不判斷文件格式：命中的一律當文字讀入再轉，
				// 所以不要把 .png、.docx 這類二進位檔寫進來。
				Include: ("**/*.typ",),

				// 排除優先於 Include。沒有要排除的檔，故為 none。
				Exclude: none,
			),

			// 生成目錄不重列 Docs：它整棵複製來源目錄，
			// 入口清單與來源一致，含各自的 Inputs，故也不用寫 EntryPoint。
		),
	),
))<ManifestV2>
