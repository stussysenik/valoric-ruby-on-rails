# One append-only event in a workspace's ordered operation log.
# Mirrors the JSONL entries written by the Node collaboration server.
class Operation < ApplicationRecord
  belongs_to :workspace

  validates :seq, presence: true, uniqueness: { scope: :workspace_id }
  validates :kind, inclusion: { in: %w[text target] }
  validates :payload, presence: true

  def to_broadcast
    {
      type: "op",
      sequence: seq,
      actor: actor,
      op: { kind: kind, node: node, value: payload }
    }
  end

  # Replays all operations in sequence to reconstruct document state.
  def self.replay(workspace)
    doc = { headline: "Untitled", body_text: "Start typing to describe your app.", target: "js" }
    where(workspace: workspace).order(:seq).each do |op|
      case op.kind
      when "text"
        doc[op.node == "headline" ? :headline : :body_text] = op.payload
      when "target"
        doc[:target] = op.payload
      end
    end
    doc
  end
end
