# Real-time collaboration channel — the WebSocket surface of the
# Valoric B2B workspace. Mirrors the Node collaboration-server.mjs
# protocol: join -> snapshot+ready, op -> validate->append->broadcast,
# leave -> cleanup. Extended with block ops for the page builder.
class CollaborationChannel < ApplicationCable::Channel
  attr_reader :workspace, :user

  def subscribed
    @workspace = Workspace.find_by(name: params[:workspace])
    unless workspace
      reject
      return
    end
    stream_from stream_name
  end

  # join { user: { id, name }, token }
  def join(data)
    return if @user

    user_data = data["user"] || {}
    user_id = user_data["id"].to_s
    user_name = user_data["name"].to_s.presence || "Guest"

    # Token auth: required when the workspace has a token set.
    if workspace.token_digest.present?
      token = data["token"].to_s
      unless workspace.authenticate_token(token)
        transmit({ type: "error", code: "unauthorized" })
        reject
        return
      end
    end

    # Capacity gate — hard seat ceiling.
    unless WorkspacePresence.instance.join(workspace.name, user_id, { id: user_id, name: user_name })
      transmit({ type: "error", code: "capacity", capacity: workspace.max_capacity })
      reject
      return
    end

    @user = { id: user_id, name: user_name, active: true }

    # Snapshot: current sequence, full op log, blocks, live state.
    transmit({
      type: "snapshot",
      seq: workspace.operations.maximum(:seq) || 0,
      ops: workspace.operations.map(&:to_broadcast),
      blocks: workspace.blocks_list
    })

    # Tell existing members about the new join.
    ActionCable.server.broadcast(stream_name, { type: "join", user: @user })

    # Send the newcomer the full member list.
    transmit({
      type: "ready",
      users: WorkspacePresence.instance.users(workspace.name),
      capacity: workspace.max_capacity
    })
  end

  # op { op: { kind, node, value, block_type, block_id, content, index } }
  def op(data)
    return transmit({ type: "error", code: "join_required" }) unless @user

    op_data = data["op"]
    unless Workspace.valid_operation?(op_data)
      return transmit({ type: "error", code: "invalid_operation" })
    end

    operation = workspace.apply_operation!(op_data, actor: @user[:id])

    # Enrich broadcast with block data for block ops
    broadcast = operation.to_broadcast
    if op_data["kind"] == "block_add"
      broadcast[:block_data] = workspace.find_block(workspace.blocks_list.last["id"])
    end

    ActionCable.server.broadcast(stream_name, broadcast)
  end

  def unsubscribed
    return unless @user && workspace
    WorkspacePresence.instance.leave(workspace.name, @user[:id])
    ActionCable.server.broadcast(stream_name, { type: "leave", id: @user[:id] })
  end

  private

  def stream_name
    "collaboration:#{workspace.name}"
  end
end
