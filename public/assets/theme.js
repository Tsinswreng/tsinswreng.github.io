/* 站點主題：跟隨系統、淺色、深色三種模式，選擇存在 localStorage。
   這是給所有頁面共用的靜態資產，必須在 <head> 以同步 <script src> 載入，
   在第一次繪製前把 data-theme 掛到 <html> 上，否則會先閃一下預設配色。
   生成頁（tools/build-site.mjs）與 Vite 建置的頁（src/components/SiteLayout.vue）
   用的都是這一份，兩邊不必各寫一遍。

   分工：
   - 顏色本身由 CSS 決定（public/assets/theme.css 的 light-dark() 與 color-scheme）。
     本腳本只決定「用哪一種顏色方案」，不寫任何色值。
   - 沒有選擇時（system）也照系統偏好算出 data-theme 再掛上；CSS 另外備了
     prefers-color-scheme 的退路，所以關掉 JS 仍會跟隨系統。
   - 系統偏好未知時退回深色（本站的底色偏好）。 */
(function () {
	"use strict";

	var Key = "tswg-theme";
	var Modes = ["system", "light", "dark"];
	var Glyphs = { system: "\u25D0", light: "\u2600", dark: "\u263E" };
	var Root = document.documentElement;
	var Media = window.matchMedia ? window.matchMedia("(prefers-color-scheme: light)") : null;
	var Mode = "system";

	function stored() {
		try {
			var Value = window.localStorage.getItem(Key);
			return Modes.indexOf(Value) >= 0 ? Value : "system";
		} catch (Error) {
			return "system";
		}
	}

	// 實際要用的配色。沒有系統偏好信息（matchMedia 缺失）時退回深色。
	function resolve(Which) {
		if (Which === "light" || Which === "dark") {
			return Which;
		}
		return Media && Media.matches ? "light" : "dark";
	}

	function labelsOf(Button) {
		try {
			return JSON.parse(Button.getAttribute("data-theme-labels") || "{}");
		} catch (Error) {
			return {};
		}
	}

	// 把當前模式寫到文檔與所有切換鈕上。meta theme-color 也跟着變，
	// 否則行動版瀏覽器的地址欄顏色會與頁面不一致。
	function paint() {
		var Scheme = resolve(Mode);
		Root.setAttribute("data-theme", Scheme);
		Root.setAttribute("data-theme-mode", Mode);
		Root.style.colorScheme = Scheme;
		var Meta = document.querySelector('meta[name="theme-color"]');
		if (Meta) {
			Meta.setAttribute("content", Scheme === "light" ? "#f6f3ec" : "#080a0e");
		}
		var Buttons = document.querySelectorAll("[data-theme-toggle]");
		for (var Index = 0; Index < Buttons.length; Index += 1) {
			var Button = Buttons[Index];
			var Labels = labelsOf(Button);
			var Label = Labels[Mode] || Mode;
			var Glyph = Button.querySelector(".theme-glyph");
			var Text = Button.querySelector(".theme-label");
			if (Glyph) {
				Glyph.textContent = Glyphs[Mode];
			}
			if (Text) {
				Text.textContent = Label;
			}
			else {
				Button.textContent = Label;
			}
			Button.setAttribute("data-theme-mode", Mode);
			Button.setAttribute("title", Labels.switch || Label);
			Button.setAttribute("aria-label", (Labels.switch || Label) + "\uFF1A" + Label);
		}
	}

	function set(Next) {
		Mode = Modes.indexOf(Next) >= 0 ? Next : "system";
		try {
			window.localStorage.setItem(Key, Mode);
		} catch (Error) {
			// 隱私模式或禁用儲存時只在本次會話生效。
		}
		paint();
	}

	function cycle() {
		set(Modes[(Modes.indexOf(Mode) + 1) % Modes.length]);
	}

	Mode = stored();
	paint();

	// 用委派監聽，Vue 這類晚掛載的頁面也接得上，不必等元素出現再綁。
	document.addEventListener("click", function (Event) {
		var Target = Event.target;
		var Button = Target && Target.closest ? Target.closest("[data-theme-toggle]") : null;
		if (!Button) {
			return;
		}
		Event.preventDefault();
		cycle();
	}, false);

	if (document.readyState === "loading") {
		document.addEventListener("DOMContentLoaded", paint, false);
	}
	else {
		paint();
	}

	// 跟隨系統時，系統切換即時反映。
	if (Media) {
		var OnSystemChange = function () {
			if (Mode === "system") {
				paint();
			}
		};
		if (Media.addEventListener) {
			Media.addEventListener("change", OnSystemChange);
		}
		else if (Media.addListener) {
			Media.addListener(OnSystemChange);
		}
	}

	// 多個分頁同步：另一個分頁改了選擇，這邊跟着換。
	window.addEventListener("storage", function (Event) {
		if (Event.key !== Key) {
			return;
		}
		Mode = stored();
		paint();
	}, false);

	window.__tswgTheme = { mode: function () { return Mode; }, set: set, cycle: cycle, refresh: paint };
})();
