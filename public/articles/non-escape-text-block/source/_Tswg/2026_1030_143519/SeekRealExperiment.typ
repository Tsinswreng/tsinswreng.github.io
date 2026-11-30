-T[2026_1030_171021][
	看skill和記憶。
	看`M:\_\Code\_Tvs\_Mvn\NoEscape\zh-Hant\index.typ`
	我記得有人做過實現,
	用 支持無轉義的格式作爲llm輸出格式
	然後得出結論說確實無轉義更好。
	你上網查一下有沒有這樣的實驗
][
````md
查到了。你記的那個「實現 + 實驗」很可能是 aider，而且不止一輪。

## 一、最直接對口的實驗：aider

2024-08-14 的〈LLMs are bad at returning code in JSON〉。設定是 133 題 Exercism Python，四個模型（claude-3-5-sonnet、deepseek-coder V2、gpt-4o 兩版）各跑 5 次，比較三種輸出通道：markdown 三反點圍欄（無轉義）／JSON function call（要轉義）／JSON strict。結論是：

- 四個模型用 JSON 全部更差；只有 gpt-4o-2024-05-13 差距落在誤差內（0.4%）。
- OpenAI 的 strict 模式（保證 JSON 合法）沒有任何改善。
- 用 JSON 時，模型寫出的代碼本身 SyntaxError 與 IndentationError 明顯變多，文中舉的例子是單引號字串裏的 `There'll` 少了一層轉義。
- Sonnet 沒有語法錯誤，分數照樣掉。作者因此認為轉義的認知負擔本身在喫推理能力，不只是語法問題。

文裏有一句話幾乎就是你文章裏那一節的英文版：*Would you write better code by typing it out normally or typing it as a properly escaped JSON string?* 原文見 [aider 2024-08-14](https://aider.chat/2024/08/14/code-in-json.html)。

更早一輪是 2023-07-02 的[基準](https://aider.chat/2023/07/02/benchmarks.html)：比較純文本 edit format 與 function call 的 JSON，結論是 plain text 最好，理由是「minimize the cognitive overhead of formatting the response」，而且複雜格式還會降低模型對輸出格式的遵循度。aider 的 SEARCH/REPLACE 正是無轉義的純文本格式，他們是「先實現、再拿基準否掉 JSON」。

## 二、同思路的實作（有實現，沒有量化）

Langroid 的 `XMLToolMessage`：字段標 `verbatim=True`，要求模型用 CDATA 包住內容、原樣輸出不做任何轉義。文件裏明說 LLM 常忘記轉義、產生壞 JSON、修補起來很麻煩，並直接引用 aider 那篇。[xml-tools.md](https://github.com/langroid/langroid/blob/main/docs/notes/xml-tools.md)

## 三、旁證：格式約束本身的代價

- EMNLP 2024〈Let Me Speak Freely?〉：JSON／XML／YAML 都壓推理，約束越嚴掉得越多；claude-3-haiku 在 JSON 加 schema 約束後從 86.99 崩到 23.44，gpt-3.5 的 XML 從 75.99 掉到 60.45；YAML 最省 token；解析錯誤不是主因。[論文](https://aclanthology.org/2024.emnlp-industry.91.pdf)
- 2026 的〈The Format Tax〉：光是「要求格式」的指令就造成大部分損失，比解碼約束更大；先自由生成、再二次轉格式可挽回。[arXiv 2604.03616](https://arxiv.org/abs/2604.03616)
- 同年的〈Capacity, Not Format〉則給出限定：能力有餘裕的模型幾乎免稅（Sonnet 88.7 vs 89.3），接近極限的模型才大掉（Haiku −36.2pp、GPT-4o-mini −28.0pp）。[arXiv 2606.09410](https://arxiv.org/abs/2606.09410)
- BAML 的 SAP 對照也側面說明 JSON 通道脆弱：其博客自述在 Berkeley function calling 上 gpt-4o-mini 用 function call 只有 19.8%，容錯解析後 92.4%。[連結](https://www.boundaryml.com/blog/schema-aligned-parsing)

## 四、但有一項反證，值得你在文章裏處理

2026-09 的〈LatentMD〉專門量 Markdown 的「邊界失敗」：9 個模型、約 37,600 次生成，38.0% 的輸出內容正確但邊界壞掉；主因是**同族對稱定界符碰撞**（內容裏的三反點撞上外層三反點），而提示「至少用四個反點」只能部分緩解——因為安全長度要模型自己算出內容中最長的同族 run 再加一，這一步模型經常做不到。Python 三引號同理，而 JSON 作為「非對稱定界符對照」反而穩健。[arXiv 2609.06993](https://arxiv.org/abs/2609.06993)

這對你的論證是一把雙刃：aider 證明「逐字符轉義」傷內容質量；LatentMD 證明「無轉義」把負擔移到了「選一個不衝突的邊界」，而可變長度定界符在毒文本場景下並不自動可靠。兩者並不矛盾（一個量內容質量，一個量邊界完整性），但「無轉義更好」若不加限定，會被這一篇頂回來。合理的限定是：在邊界碰撞罕見的常規代碼／文本場景下，無轉義在內容質量與格式遵循上更好；內容本身滿是定界符時，現有證據不足。

## 五、我沒找到的

沒有找到「以自訂 heredoc 式無轉義格式（可換詞或可加長）作為 LLM 輸出格式、與 JSON 做受控對照」的第三方實驗。aider 用的是 markdown 圍欄，Langroid 用的是 CDATA，都只是無轉義語法的既有形態；像 jsonr 這種在 JSON 基底上自造 heredoc 的方案，網上沒有現成 benchmark。也就是說，你記憶中的「確實無轉義更好」有 aider 這條硬證據撐着，但「自訂無轉義格式比現成格式更好」這一步仍未被測過——這恰好是文章可以誠實標為空白的點。

順帶把這次查證的要點與連結記進了記憶（`Mvn/NoEscape.typ` 末尾新增一節），免得下次重查。
````
]

-T[2026_1030_171952][
	你講得亂刺八糟的。
	看elucidate 重新講一遍！
][
````md
## 先說結論

要回答的問題是：網上有沒有人把「無轉義格式」當作大模型的輸出格式，並透過實驗得出「無轉義更好」的結論。

答案分三層：

- 有直接對口的實驗，結論支持你的判斷。
- 也有工程實現採用這種做法，但沒有量化數據。
- 另有一項實驗指出無轉義自身也有代價，它決定了你的結論必須加上甚麼限定。

## 一、最直接的實驗：aider 比較純文本與 JSON

aider 是一個命令行編程助手，它需要模型輸出「要修改的代碼」，因此必須規定一種輸出格式。它最終採用純文本的 SEARCH/REPLACE 區塊，這種格式不需要任何轉義。

2024 年 8 月 14 日，aider 發布了[基準測試](https://aider.chat/2024/08/14/code-in-json.html)，設定如下：

- 取 133 道 Exercism Python 練習題；
- 用四個模型，每個模型跑五次；
- 比較三種輸出通道：markdown 三反點圍欄（無轉義）、JSON 函數調用（要轉義）、JSON 嚴格模式。

結果有三條。

1. 四個模型改用 JSON 後，分數全部下降；只有 gpt-4o-2024-05-13 的差距落在誤差範圍內，為 0.4 個百分點。
2. OpenAI 的嚴格模式能保證 JSON 語法正確，但分數沒有任何改善。
3. 改用 JSON 後，模型寫出的 Python 代碼本身語法錯誤變多，原因是轉義寫錯。文中舉的例子是字符串 `There'll`：其中的單引號需要多寫一層反斜槓，模型漏掉了這一層。

還有一條更關鍵的觀察：claude-3-5-sonnet 用 JSON 時沒有出現語法錯誤，分數仍然下降。作者因此認為，轉義不只製造語法錯誤，還佔用了模型原本用於解題的注意力。

更早一輪是 2023 年 7 月 2 日的[基準測試](https://aider.chat/2023/07/02/benchmarks.html)，比較純文本格式與函數調用的 JSON。結論是純文本最好，理由是要求模型兼顧格式會增加認知負擔；而且格式越複雜，模型越容易不遵守規定的輸出格式。

這兩輪合起來，正好對應你文章「對輸出代碼的一方更友好」一節的兩個論點：轉義不可靠，所以語法錯誤增多；轉義浪費注意力，所以即使沒有語法錯誤也會掉分。

## 二、有實現而無量化：Langroid

Langroid 是一個 Python 的智能體框架。它的 `XMLToolMessage` 允許把工具參數聲明為原樣輸出，要求模型用 CDATA 包裹內容，一字不改。

Langroid 這樣做的理由寫在[它的文檔](https://github.com/langroid/langroid/blob/main/docs/notes/xml-tools.md)裏：大模型常常忘記轉義，導致整個 JSON 壞掉，而修補壞掉的 JSON 很麻煩；文檔同時引用了 aider 上述實驗。

這是一個真實的工程選擇，說明有人認為無轉義通道值得做。但它沒有給出對照數據，因此只能算旁證。

## 三、旁證：格式約束本身有代價

這一批研究不是直接比較「轉義」與「不轉義」，而是比較「自由文本」與「受約束的結構化輸出」。它們支持你文章中的一部分判斷，但不夠精確。

- EMNLP 2024 的[《Let Me Speak Freely?》](https://aclanthology.org/2024.emnlp-industry.91.pdf)測試 JSON、XML、YAML 三種格式對推理任務的影響。結論是三者都讓推理變差，約束越嚴，掉得越多。例如 claude-3-haiku 在 JSON 之上再加一層字段模式約束後，準確率從 86.99 降到 23.44；gpt-3.5 用 XML 時，準確率從 75.99 降到 60.45。作者還指出解析錯誤不是主因，因為多數模型的解析錯誤接近零。三種格式之間也沒有哪一種穩定勝出。
- 2026 年的[《The Format Tax》](https://arxiv.org/abs/2604.03616)把損失拆開後發現，光是「要求模型用某種格式回答」這句指令就造成了大部分損失，解碼階段的約束只佔小部分。若先讓模型自由作答，再把答案轉成目標格式，可以挽回大部分損失。
- 同年的[《Capacity, Not Format》](https://arxiv.org/abs/2606.09410)補上一條限定。能力有餘裕的模型幾乎不受影響，例如 Sonnet 用 JSON 得 88.7，用自由推理得 89.3；接近能力上限的模型才會大幅下降，例如 Haiku 下降 36.2 個百分點，GPT-4o-mini 下降 28.0 個百分點。
- BAML 的[對照實驗](https://www.boundaryml.com/blog/schema-aligned-parsing)顯示，在 Berkeley 函數調用基準上，gpt-4o-mini 用函數調用只得 19.8%，改用容錯解析後得 92.4%。這說明 JSON 通道本身脆弱，但 BAML 的解法是修補解析，並非取消轉義。

可見這些結果支持「格式負擔會傷模型表現」，但它們都沒有把轉義單獨抽出來測，因此不能單獨證明「無轉義比有轉義好」。

## 四、反方向的實驗：無轉義自身也有代價

2026 年 9 月的[《LatentMD》](https://arxiv.org/abs/2609.06993)專門測量 Markdown 的邊界失敗，也就是圍欄與內容衝突、輸出被提前截斷的情形。設定是 4179 個提示、9 個模型、約 37600 次生成。

結果如下。

- 38.0% 的輸出內容正確，但邊界壞掉。
- 主因是同一家族對稱定界符碰撞：內容裏的三反點撞上外層的三反點。
- 提示模型「至少用四個反點」只能部分緩解。原因是安全長度要求模型先算出內容中最長的一段同族反點，再加一，而這一步模型經常算錯。
- Python 三引號有同樣問題。
- JSON 作為對照反而穩健，因為 JSON 的定界符不以重複次數區分開合，內容中的引號必須轉義才能出現。

由此可見，無轉義方案是把負擔從「逐個字符轉義」改成「挑一個不衝突的邊界」。前者模型容易漏改，後者模型容易算錯。所以「無轉義更好」目前是有條件的：在內容很少含定界符的常規代碼與文本場景，無轉義在內容質量上更好；在內容滿是定界符的場景，現有實驗並未證明無轉義更可靠，反而顯示對稱定界符會碰撞。

## 五、沒有找到的部分

我沒有找到任何人把「自訂的 heredoc 式無轉義格式」當作大模型輸出格式，並與 JSON 做受控對照。這種格式可以換終止詞或加長定界符，你在 Jsonr 項目裏做的 jsonr 就屬於這一類。aider 用的是 markdown 圍欄，Langroid 用的是 CDATA，兩者都只是直接使用既有語法。

因此，文章可以這樣引用：

- aider 的兩輪基準測試，支撐「轉義不可靠、浪費注意力」；
- Langroid 的文檔，支撐「已有工程實現選擇無轉義通道」；
- LatentMD，說明無轉義的代價是邊界選擇，並把結論限定在定界符碰撞罕見的場景；
- 把「自訂無轉義格式優於 JSON」標為尚未被第三方實驗驗證。

這樣既不虛弱，也不會被反例推翻。
````
]