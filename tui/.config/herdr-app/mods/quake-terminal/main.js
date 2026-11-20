import { View, div } from "gpui-kit";
import { h_flex } from "gpui-base";
import {
  checking,
  closeOverlay,
  focused,
  hc,
  nextCommand,
  notify,
  openOverlay,
  panes,
  props,
  run,
  spaces,
  terminals,
  theme,
} from "herdr";

const SPACE_LABEL = "quake-terminal.space";
const WIDTH = 0.7;
const HEIGHT = 0.4;

export default class QuakeTerminal extends View {
  init(_props, cx) {
    this.props = props() ?? {};
    this.window = null;
    this.leaving = false;
    if (this.props.role === "bar" || checking()) return;

    // One always-visible, zero-size controller receives shortcuts even while
    // the terminal is hidden. Serial commands cannot launch duplicate shells.
    cx.spawn(async (cx) => {
      for (;;) {
        const command = await nextCommand();
        if (command === "toggle") {
          try {
            await this.toggle();
          } catch (error) {
            notify({
              title: "Quake terminal",
              body: String(error),
              level: "error",
            });
          }
        } else if (command === `closed:${this.window?.id}`) {
          this.hide(false);
        }
        cx.notify();
      }
    });
  }

  async toggle() {
    if (this.window) {
      this.hide();
      return;
    }
    const space = spaces().find((s) => s.active);
    if (!space)
      throw new Error("Open a space before opening its Quake terminal.");
    const previous = focused();
    const folder =
      previous?.cwd ||
      panes().find((p) => p.tab === previous?.tab && p.cwd)?.cwd ||
      space.folder;
    let terminal = terminals().find(
      (t) => t.state === "live" && t.labels?.[SPACE_LABEL] === space.id,
    )?.address;

    // The app snapshot can still say "live" just after the shell exits.
    if (terminal) {
      const result = await hc(["get", terminal]);
      if (result.code !== 0 && result.code !== 3) {
        throw new Error(result.stderr || "Could not inspect the space shell.");
      }
      if (result.code === 3 || JSON.parse(result.stdout).state !== "live")
        terminal = null;
    }

    if (!terminal) {
      const args = [
        "run",
        "--json",
        "--bg",
        "--keep",
        "--no-parent",
        "--no-notify",
        "--label",
        `${SPACE_LABEL}=${space.id}`,
      ];
      if (space.machine) args.push("--on", space.machine);
      if (folder) args.push("--cwd", folder);
      const result = await hc(args);
      if (result.code !== 0)
        throw new Error(result.stderr || "Could not start the shell.");
      terminal = JSON.parse(result.stdout).address;
      if (!terminal)
        throw new Error("Herdr-core did not return a terminal address.");
    }
    // Never steal focus from a tab selected while the shell was starting.
    const now = focused();
    if (
      this.leaving ||
      now?.space !== previous?.space ||
      now?.tab !== previous?.tab
    )
      return;

    const { width: viewportWidth } = window.viewport_size();
    const id = openOverlay({
      kind: "popup",
      frame: "none",
      width: WIDTH,
      height: HEIGHT,
      at: { x: Math.round((viewportWidth * (1 - WIDTH)) / 2), y: 0 },
      layout: {
        id: "quake-window",
        type: "column",
        background: "surface",
        border: { width: 1, color: "border" },
        children: [
          {
            id: "quake-bar",
            type: "block",
            size: { px: 32 },
            content: {
              mod: "quake-terminal",
              props: { role: "bar", terminal, space: space.name },
            },
          },
          { id: "quake-shell", type: "block", content: { terminal } },
        ],
      },
    });
    this.window = { id, terminal, previous, space: space.id };
  }

  hide(close = true, restore = true) {
    const window = this.window;
    if (!window) return;
    this.window = null;
    const now = focused();
    if (close) closeOverlay(window.id);
    const previous = window.previous;
    // A click into another pane or a space/tab switch owns the new focus.
    if (
      !restore ||
      now?.terminal !== window.terminal ||
      now?.space !== previous?.space ||
      now?.tab !== previous?.tab
    )
      return;
    if (previous.pane && panes().some((p) => p.pane === previous.pane)) {
      run("pane.focus", { pane: previous.pane });
    } else if (
      previous.terminal &&
      terminals().some(
        (t) => t.address === previous.terminal && t.state === "live",
      )
    ) {
      run("pane.focus", { terminal: previous.terminal });
    }
  }

  close() {
    if (this.props.role === "bar") {
      run(`quake-terminal.closed:${this.props.overlay}`);
    } else {
      this.leaving = true;
      this.hide(true, false);
    }
    // Hiding, hot reload and app quit must never kill the core shell.
  }

  render() {
    if (this.props.role !== "bar") {
      if (
        this.window &&
        spaces().find((s) => s.active)?.id !== this.window.space
      ) {
        this.hide(true, false);
      }
      return div();
    }
    const t = theme();
    const terminal = terminals().find(
      (item) => item.address === this.props.terminal,
    );
    return h_flex()
      .size_full()
      .px(12)
      .gap(12)
      .items_center()
      .bg(t.chrome)
      .border_b(1)
      .border_color(t.border)
      .text_size(12)
      .child(
        div().text_color(t.foreground).font_semibold().child(this.props.space),
      )
      .child(
        div()
          .flex_1()
          .truncate()
          .text_color(t.muted)
          .child(terminal?.foreground?.cwd || terminal?.cwd || ""),
      )
      .child(
        div()
          .id("quake-hide")
          .px(8)
          .py(3)
          .rounded(4)
          .cursor_pointer()
          .text_color(t.muted)
          .hover((s) => s.bg(t.hover).text_color(t.foreground))
          .on_mouse_down("left", (_event, cx) => cx.stop_propagation())
          .on_click(() => closeOverlay(this.props.overlay))
          .child("Hide  Alt+T"),
      );
  }
}
