# Public site viewer — renders published workspaces at a public URL.
# Sites are served from /sites/:name for SEO-friendly permalinks.
class SitesController < ApplicationController
  skip_auth_for :show
  layout "site"

  def show
    @workspace = Workspace.find_by!(name: params[:name] || params[:id])
    unless @workspace.published?
      render plain: "This site is not published.", status: :not_found
      return
    end
    @page = @workspace.find_page_by_slug(params[:slug] || "home") || @workspace.home_page
    render html: site_html, layout: "site"
  end

  private

  def site_html
    ApplicationController.render(
      partial: "sites/page",
      locals: { workspace: @workspace, page: @page },
      layout: false
    ) || render_site_fallback
  end

  def render_site_fallback
    blocks_html = (@page&.dig("blocks") || []).map { |block|
      render_block_to_html(block)
    }.join("\n")

    <<~HTML
      <div class="vsn-site">
        <head>
          <title>#{escape_html(@workspace.meta_title)}</title>
          <meta name="description" content="#{escape_html(@workspace.meta_description)}">
          <style>#{site_css}</style>
        </head>
        <body>
          #{blocks_html}
        </body>
      </div>
    HTML
  end

  def render_block_to_html(block)
    c = block["content"] || {}
    case block["type"]
    when "hero"
      <<~HTML
        <section class="vsn-hero">
          <h1 class="vsn-hero__title">#{escape_html(c["headline"])}</h1>
          <p class="vsn-hero__subtitle">#{escape_html(c["subheadline"])}</p>
          <a href="#{escape_html(c["cta_url"])}" class="vsn-hero__cta">#{escape_html(c["cta_text"])}</a>
        </section>
      HTML
    when "text"
      <<~HTML
        <section class="vsn-text"><p>#{escape_html(c["text"])}</p></section>
      HTML
    when "features"
      items = (c["items"] || []).map { |item|
        <<~HTML
          <div class="vsn-feature"><h3>#{escape_html(item["title"])}</h3><p>#{escape_html(item["description"])}</p></div>
        HTML
      }.join("")
      <<~HTML
        <section class="vsn-features">
          #{c["title"] ? "<h2 class=\"vsn-features__title\">#{escape_html(c["title"])}</h2>" : ""}
          #{items}
        </section>
      HTML
    when "cta"
      <<~HTML
        <section class="vsn-cta">
          <h2>#{escape_html(c["headline"])}</h2>
          <a href="#{escape_html(c["button_url"])}" class="vsn-cta__btn">#{escape_html(c["button_text"])}</a>
        </section>
      HTML
    when "spacer"
      %(<div class="vsn-spacer" style="height:#{c["height"] || 48}px;"></div>)
    else
      ""
    end
  end

  def site_css
    <<~CSS
      *{margin:0;padding:0;box-sizing:border-box}
      body{font-family:system-ui,-apple-system,sans-serif;background:#0E0E10;color:#EDEDF0;line-height:1.5;-webkit-font-smoothing:antialiased}
      .vsn-hero{padding:80px 40px;text-align:center;background:linear-gradient(135deg,#17171C 0%,#1F1F26 100%)}
      .vsn-hero__title{font-size:42px;font-weight:700;margin:0 0 12px;letter-spacing:-0.02em}
      .vsn-hero__subtitle{font-size:18px;color:#9A9AA6;margin:0 0 24px}
      .vsn-hero__cta{display:inline-block;padding:12px 28px;background:#5C7CFF;color:#fff;text-decoration:none;border-radius:999px;font-weight:600}
      .vsn-text{padding:48px 40px;max-width:720px;margin:0 auto}
      .vsn-text p{font-size:16px;line-height:1.7;color:#EDEDF0}
      .vsn-features{padding:60px 40px;background:#17171C}
      .vsn-features__title{font-size:28px;font-weight:700;text-align:center;margin:0 0 32px}
      .vsn-feature{max-width:600px;margin:0 auto 24px}
      .vsn-feature h3{font-size:18px;margin:0 0 4px}
      .vsn-feature p{font-size:14px;color:#9A9AA6;margin:0}
      .vsn-cta{padding:80px 40px;text-align:center;background:#5C7CFF;color:#fff}
      .vsn-cta h2{font-size:32px;font-weight:700;margin:0 0 16px}
      .vsn-cta__btn{display:inline-block;padding:12px 28px;background:#fff;color:#5C7CFF;text-decoration:none;border-radius:999px;font-weight:600}
      .vsn-spacer{background:transparent;border-bottom:1px dashed #2C2C35}
    CSS
  end

  def escape_html(str)
    str.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub('"', "&quot;").gsub("'", "&#39;")
  end
end
