# Generates the emitted artifacts for each target lane.
# These are the Valoric B2B "northstar" exports: the page projected
# into a self-contained JS widget or a CSS stylesheet.
class Export
  # The Valoric light token set (shared with the TS harness).
  LIGHT_TOKENS = {
    "color-bg" => "#FFFFFF",
    "color-surface" => "#F7F7F8",
    "color-surface-2" => "#E5E5E8",
    "color-border" => "#D4D4D9",
    "color-border-strong" => "#C2C2CC",
    "color-text" => "#111118",
    "color-text-dim" => "#575766",
    "color-text-faint" => "#8E8E99",
    "color-accent" => "#5C7CFF",
    "color-accent-hover" => "#4665E0",
    "color-accent-pressed" => "#2C4299",
    "color-danger" => "#E53935",
    "type-display" => "28px / 34px",
    "type-title" => "20px / 26px",
    "type-heading" => "15px / 20px",
    "type-body" => "13px / 18px",
    "type-label" => "12px / 16px",
    "type-caption" => "11px / 14px",
    "radius-control" => "2px",
    "radius-card" => "4px",
    "radius-panel" => "6px",
    "radius-dialog" => "8px",
    "radius-pill" => "999px"
  }.freeze

  DARK_TOKENS = {
    "color-bg" => "#0E0E10",
    "color-surface" => "#17171C",
    "color-surface-2" => "#1F1F26",
    "color-border" => "#2C2C35",
    "color-border-strong" => "#3A3A45",
    "color-text" => "#EDEDF0",
    "color-text-dim" => "#9A9AA6",
    "color-text-faint" => "#63636E",
    "color-accent" => "#5C7CFF",
    "color-accent-hover" => "#7192FF",
    "color-accent-pressed" => "#4665E0",
    "color-danger" => "#FF5C5C"
  }.freeze

  def self.northstar_js(workspace)
    tokens = token_json
    pages_json = JSON.generate(workspace.pages_list)
    <<~JS
      // Valoric northstar.js — generated #{Time.now.utc.iso8601}
      // Workspace: #{escape_js(workspace.name)}
      // Target: js
      // Sequence: #{workspace.operations.maximum(:seq) || 0}
      (function () {
        "use strict";
        var TOKENS = #{tokens};
        var DOC = #{doc_json(workspace)};
        var PAGES = #{pages_json};
        var BLOCKS = (PAGES[0] && PAGES[0].blocks) || [];

        function el(tag, props, children) {
          var node = document.createElement(tag);
          for (var k in props) { node[k] = props[k]; }
          (children || []).forEach(function (c) {
            node.appendChild(typeof c === "string" ? document.createTextNode(c) : c);
          });
          return node;
        }

        function renderBlock(block) {
          switch (block.type) {
            case "hero":
              return el("section", { className: "vsn-hero" }, [
                el("h1", { className: "vsn-hero__title", textContent: block.content.headline }),
                el("p", { className: "vsn-hero__subtitle", textContent: block.content.subheadline }),
                el("a", { className: "vsn-hero__cta", href: block.content.cta_url, textContent: block.content.cta_text })
              ]);
            case "text":
              return el("section", { className: "vsn-text" }, [
                el("p", { textContent: block.content.text })
              ]);
            case "features":
              var items = (block.content.items || []).map(function (item) {
                return el("div", { className: "vsn-feature" }, [
                  el("h3", { textContent: item.title }),
                  el("p", { textContent: item.description })
                ]);
              });
              return el("section", { className: "vsn-features" }, [
                block.content.title ? el("h2", { className: "vsn-features__title", textContent: block.content.title }) : null
              ].concat(items));
            case "image":
              return el("section", { className: "vsn-image" }, [
                el("img", { className: "vsn-image__img", src: block.content.url, alt: block.content.alt || "" })
              ]);
            case "cta":
              return el("section", { className: "vsn-cta" }, [
                el("h2", { textContent: block.content.headline }),
                el("a", { className: "vsn-cta__btn", href: block.content.button_url, textContent: block.content.button_text })
              ]);
            case "spacer":
              return el("div", { className: "vsn-spacer", style: "height:" + (block.content.height || 48) + "px" });
            default:
              return el("div");
          }
        }

        function mount(root) {
          var box = el("div", { className: "valoric-northstar" });
          BLOCKS.forEach(function (block) { box.appendChild(renderBlock(block)); });
          box.style.cssText = "font-family:system-ui,sans-serif;background:" +
            TOKENS["color-bg"] + ";color:" + TOKENS["color-text"] + ";";
          root.appendChild(box);
          return box;
        }

        if (typeof window !== "undefined") {
          window.ValoricNorthstar = { mount: mount, tokens: TOKENS, blocks: BLOCKS };
        }
        if (typeof module !== "undefined") { module.exports = { mount: mount } };
      })();
    JS
  end

  def self.northstar_css(workspace)
    t = DARK_TOKENS.merge(LIGHT_TOKENS) { |_k, _old, new_val| new_val }
    <<~CSS
      /* Valoric northstar.css — generated #{Time.now.utc.iso8601} */
      /* Workspace: #{workspace.name} */
      /* Target: css */
      /* Sequence: #{workspace.operations.maximum(:seq) || 0} */
      :root {
        --color-bg: #{t["color-bg"]};
        --color-surface: #{t["color-surface"]};
        --color-surface-2: #{t["color-surface-2"]};
        --color-border: #{t["color-border"]};
        --color-border-strong: #{t["color-border-strong"]};
        --color-text: #{t["color-text"]};
        --color-text-dim: #{t["color-text-dim"]};
        --color-text-faint: #{t["color-text-faint"]};
        --color-accent: #{t["color-accent"]};
        --color-accent-hover: #{t["color-accent-hover"]};
        --color-accent-pressed: #{t["color-accent-pressed"]};
        --color-danger: #{t["color-danger"]};
        --radius-control: #{t["radius-control"]};
        --radius-card: #{t["radius-card"]};
        --radius-panel: #{t["radius-panel"]};
        --radius-dialog: #{t["radius-dialog"]};
        --radius-pill: #{t["radius-pill"]};
      }
      .valoric-northstar {
        font-family: system-ui, sans-serif;
        background: var(--color-bg);
        color: var(--color-text);
      }
      .vsn-hero { padding: 80px 24px; text-align: center; background: var(--color-surface); }
      .vsn-hero__title { font-size: 42px; font-weight: 700; margin: 0 0 12px; }
      .vsn-hero__subtitle { font-size: 18px; color: var(--color-text-dim); margin: 0 0 24px; }
      .vsn-hero__cta {
        display: inline-block; padding: 12px 24px; background: var(--color-accent);
        color: #fff; text-decoration: none; border-radius: var(--radius-pill); font-weight: 600;
      }
      .vsn-text { padding: 40px 24px; max-width: 720px; margin: 0 auto; }
      .vsn-text p { font-size: 16px; line-height: 1.7; margin: 0; }
      .vsn-features { padding: 60px 24px; background: var(--color-surface); }
      .vsn-features__title { text-align: center; font-size: 28px; font-weight: 700; margin: 0 0 32px; }
      .vsn-feature { max-width: 720px; margin: 0 auto 24px; }
      .vsn-feature h3 { font-size: 18px; margin: 0 0 4px; }
      .vsn-feature p { color: var(--color-text-dim); margin: 0; }
      .vsn-cta { padding: 60px 24px; text-align: center; background: var(--color-accent); color: #fff; }
      .vsn-cta h2 { font-size: 28px; margin: 0 0 16px; }
      .vsn-cta__btn {
        display: inline-block; padding: 12px 24px; background: #fff; color: var(--color-accent);
        text-decoration: none; border-radius: var(--radius-pill); font-weight: 600;
      }
      .vsn-spacer { background: transparent; }
    CSS
  end

  class << self
    private

    def token_json
      JSON.generate(LIGHT_TOKENS)
    end

    def doc_json(workspace)
      JSON.generate({ headline: workspace.headline, copy: workspace.body_text })
    end

    def blocks_to_html(blocks)
      return "[]" if blocks.blank?
      JSON.generate(blocks)
    end

    def escape_js(str)
      str.to_s.gsub("\\", "\\\\\\\\").gsub("'", "\\\\'").gsub("\"", "\\\\\"")
    end

    def escape_css(str)
      str.to_s.gsub("\\", "\\\\\\\\").gsub("\n", "\\n").gsub("\"", "\\\\\"")
    end
  end
end
