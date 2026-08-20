module ApplicationHelper
  def greeting
    hour = Time.current.hour
    case hour
    when 5..11 then "Good morning"
    when 12..16 then "Good afternoon"
    when 17..21 then "Good evening"
    else "Working late"
    end
  end

  def block_icon(type)
    case type
    when "hero" then "★"
    when "text" then "¶"
    when "features" then "≡"
    when "cta" then "→"
    when "spacer" then "↕"
    else "□"
    end
  end
end
