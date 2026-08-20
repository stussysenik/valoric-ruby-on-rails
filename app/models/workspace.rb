# A Valoric B2B workspace: a site with multiple pages, each composed of
# ordered blocks. Bounded seat capacity, optional token auth, and an
# append-only operation log.
class Workspace < ApplicationRecord
  has_secure_password :token, validations: false

  has_many :operations, -> { order(:seq) }, dependent: :destroy
  belongs_to :user, optional: true

  validates :name, presence: true, uniqueness: true, length: { maximum: 80 },
            format: { with: /\A[a-zA-Z0-9_-]+\z/, message: "only letters, numbers, dash, underscore" }
  validates :max_capacity, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1000 }
  validates :target, inclusion: { in: %w[js css] }
  validates :headline, length: { maximum: 5000 }, allow_blank: true
  validates :body_text, length: { maximum: 5000 }, allow_blank: true

  before_validation :normalize_name
  before_validation :set_defaults, on: :create

  # Block type registry
  BLOCK_TYPES = %w[hero text features cta image spacer].freeze

  # The 1000-seat hard ceiling from the B2B spec.
  SEAT_CEILING = 1000

  def self.authenticate(name, raw_token)
    workspace = find_by(name: name)
    return nil unless workspace
    return workspace if workspace.token_digest.blank?
    workspace.authenticate_token(raw_token.to_s) ? workspace : nil
  end

  def active_sessions
    @active_sessions ||= 0
  end

  def active_sessions=(count)
    @active_sessions = count
  end

  def full?
    active_sessions >= max_capacity
  end

  def seat_room
    [max_capacity - active_sessions, 0].max
  end

  # --- Pages ---

  def pages_list
    list = pages || []
    # If pages is empty but we have blocks, migrate blocks to home page
    if list.empty? && blocks.present? && blocks.is_a?(Array) && blocks.any?
      home_page = { "id" => SecureRandom.uuid, "slug" => "home", "title" => "Home", "blocks" => blocks }
      list = [home_page]
      self.pages = list
      self.blocks = nil
      save! if persisted?
    end
    list
  end

  def home_page
    pages_list.first
  end

  def find_page(page_id)
    pages_list.find { |p| p["id"] == page_id }
  end

  def find_page_by_slug(slug)
    pages_list.find { |p| p["slug"] == slug }
  end

  def add_page(title = "New Page", slug = nil)
    slug ||= title.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/(^-|-$)/, "").presence || "page-#{pages_list.length + 1}"
    page = {
      "id" => SecureRandom.uuid,
      "slug" => slug,
      "title" => title,
      "blocks" => [{ "id" => SecureRandom.uuid, "type" => "hero", "content" => default_content_for("hero").merge("headline" => title) }]
    }
    self.pages = pages_list + [page]
    save!
    page
  end

  def remove_page(page_id)
    self.pages = pages_list.reject { |p| p["id"] == page_id }
    save!
  end

  def update_page(page_id, attrs)
    self.pages = pages_list.map do |p|
      if p["id"] == page_id
        p.merge(attrs.stringify_keys)
      else
        p
      end
    end
    save!
  end

  # --- Block management (convenience for home page) ---

  def blocks_list
    home_page&.dig("blocks") || []
  end

  def blocks_list=(block_array)
    update_home_page_blocks(block_array)
  end

  def find_block(block_id)
    blocks_list.find { |b| b["id"] == block_id }
  end

  def add_block(type, content = {}, page_id: nil)
    page = page_id ? find_page(page_id) : home_page
    return false unless page && BLOCK_TYPES.include?(type)
    block = {
      "id" => SecureRandom.uuid,
      "type" => type,
      "content" => default_content_for(type).merge(content)
    }
    page["blocks"] = (page["blocks"] || []) + [block]
    save_page(page)
    block
  end

  def update_block(block_id, content)
    page = find_page_by_block(block_id)
    return false unless page
    page["blocks"] = (page["blocks"] || []).map do |b|
      b["id"] == block_id ? b.merge("content" => b["content"].merge(content)) : b
    end
    save_page(page)
  end

  def remove_block(block_id)
    page = find_page_by_block(block_id)
    return false unless page
    page["blocks"] = (page["blocks"] || []).reject { |b| b["id"] == block_id }
    save_page(page)
  end

  def reorder_block(block_id, new_index)
    page = find_page_by_block(block_id)
    return false unless page
    list = page["blocks"] || []
    idx = list.index { |b| b["id"] == block_id }
    return false unless idx
    block = list.delete_at(idx)
    new_index = [[new_index, 0].max, list.length].min
    list.insert(new_index, block)
    page["blocks"] = list
    save_page(page)
  end

  # --- Snapshot & ops ---

  def snapshot
    {
      name: name,
      sequence: operations.maximum(:seq) || 0,
      target: target,
      document: { headline: headline, copy: body_text },
      pages: pages_list,
      blocks: blocks_list, # convenience for single-page mode
      published: published,
      published_at: published_at,
      capacity: max_capacity,
      active: active_sessions,
      ops: operations.map { |o| o.to_broadcast }
    }
  end

  def self.valid_operation?(op)
    return false unless op.is_a?(Hash)
    kind = op["kind"]
    if kind == "target"
      %w[js css].include?(op["value"])
    elsif kind == "text"
      node = op["node"]
      value = op["value"]
      %w[headline copy].include?(node) && value.is_a?(String) && value.length <= 5000
    elsif kind == "block_add"
      BLOCK_TYPES.include?(op["block_type"])
    elsif kind == "block_update"
      op["block_id"].is_a?(String) && op["content"].is_a?(Hash)
    elsif kind == "block_remove"
      op["block_id"].is_a?(String)
    elsif kind == "block_reorder"
      op["block_id"].is_a?(String) && op["index"].is_a?(Integer)
    elsif kind == "page_add"
      op["title"].is_a?(String)
    elsif kind == "page_remove"
      op["page_id"].is_a?(String)
    elsif kind == "page_update"
      op["page_id"].is_a?(String)
    else
      false
    end
  end

  def apply_operation!(op, actor: "system")
    seq = (operations.maximum(:seq) || 0) + 1
    payload_value = op["value"] || op["block_type"] || op["block_id"] || op["index"] || op["page_id"] || op["title"]
    operation = operations.create!(seq: seq, actor: actor, kind: op["kind"], node: op["node"], payload: payload_value)
    apply_to_document!(op)
    apply_block_op!(op) if op["kind"].start_with?("block_")
    apply_page_op!(op) if op["kind"].start_with?("page_")
    save!
    operation
  end

  def to_export(format:)
    case format.to_s
    when "js"
      Export.northstar_js(self)
    when "css"
      Export.northstar_css(self)
    else
      raise ArgumentError, "unsupported target: #{format}"
    end
  end

  private

  def normalize_name
    self.name = name.to_s.strip.downcase
  end

  def set_defaults
    self.max_capacity ||= SEAT_CEILING
    self.target ||= "js"
    self.headline ||= "Untitled"
    self.body_text ||= "Start typing to describe your app."
    self.blocks ||= default_blocks
    self.pages ||= default_pages
    self.meta_title ||= name.to_s.humanize
    self.meta_description ||= "Built with Valoric"
  end

  def default_blocks
    [{ "id" => SecureRandom.uuid, "type" => "hero", "content" => default_content_for("hero") }]
  end

  def default_pages
    [
      { "id" => SecureRandom.uuid, "slug" => "home", "title" => "Home", "blocks" => default_blocks }
    ]
  end

  def default_content_for(type)
    case type
    when "hero"
      { "headline" => "Welcome to #{name}", "subheadline" => "Built with Valoric", "cta_text" => "Get Started", "cta_url" => "#" }
    when "text"
      { "text" => "Add your content here." }
    when "features"
      { "title" => "Features", "items" => [{ "title" => "Feature 1", "description" => "Description" }] }
    when "cta"
      { "headline" => "Ready to get started?", "button_text" => "Sign Up", "button_url" => "#" }
    when "image"
      { "url" => "", "alt" => "" }
    when "spacer"
      { "height" => 48 }
    else
      {}
    end
  end

  def update_home_page_blocks(block_array)
    list = pages_list
    if list.empty?
      list = [{ "id" => SecureRandom.uuid, "slug" => "home", "title" => "Home", "blocks" => block_array }]
    else
      list[0]["blocks"] = block_array
    end
    self.pages = list
    save!
  end

  def find_page_by_block(block_id)
    pages_list.find { |p| (p["blocks"] || []).any? { |b| b["id"] == block_id } }
  end

  def save_page(page)
    self.pages = pages_list.map { |p| p["id"] == page["id"] ? page : p }
    save!
  end

  def apply_to_document!(op)
    case op["kind"]
    when "text"
      self[op["node"] == "headline" ? :headline : :body_text] = op["value"]
    when "target"
      self.target = op["value"]
    end
  end

  def apply_block_op!(op)
    case op["kind"]
    when "block_add"
      add_block(op["block_type"], op["content"] || {})
    when "block_update"
      update_block(op["block_id"], op["content"])
    when "block_remove"
      remove_block(op["block_id"])
    when "block_reorder"
      reorder_block(op["block_id"], op["index"])
    end
  end

  def apply_page_op!(op)
    case op["kind"]
    when "page_add"
      add_page(op["title"], op["slug"])
    when "page_remove"
      remove_page(op["page_id"])
    when "page_update"
      update_page(op["page_id"], op["content"] || {})
    end
  end
end
