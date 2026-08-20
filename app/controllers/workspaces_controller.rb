# Workspace CRUD, target export, and JSONL replay.
class WorkspacesController < ApplicationController
  skip_after_action :verify_same_origin_request, only: [:export, :replay]
  before_action :set_workspace, only: [:show, :update, :destroy, :export, :replay, :publish, :unpublish]
  before_action :require_workspace_access, only: [:show, :update, :destroy, :export, :replay, :publish, :unpublish]

  def show
    respond_to do |format|
      format.html
      format.json { render json: @workspace.snapshot }
    end
  end

  def new
    @workspace = current_user.workspaces.new
  end

  def create
    @workspace = current_user.workspaces.new(workspace_create_params)
    if @workspace.save
      redirect_to workspace_path(@workspace.name)
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @workspace.update(workspace_update_params)
      redirect_to workspace_path(@workspace.name)
    else
      render :show, status: :unprocessable_entity
    end
  end

  def destroy
    @workspace.destroy!
    redirect_to dashboard_path, notice: "Workspace '#{@workspace.name}' deleted."
  end

  # Target export: download the emitted artifact.
  # Skip the same-origin JS check — these are explicit download endpoints.
  def export
    format = params[:target].presence || @workspace.target
    unless %w[js css].include?(format.to_s)
      return render plain: "unsupported target: #{format}", status: :bad_request
    end
    content = @workspace.to_export(format: format)
    filename = "northstar.#{format}"
    send_data content, filename: filename, type: format == "js" ? "application/javascript" : "text/css", disposition: "attachment"
  end

  # Publish: make the site publicly accessible.
  def publish
    @workspace.update!(published: true, published_at: Time.current)
    redirect_to workspace_path(@workspace.name), notice: "Site published! View it at /sites/#{@workspace.name}"
  end

  # Unpublish: take the site offline.
  def unpublish
    @workspace.update!(published: false, published_at: nil)
    redirect_to workspace_path(@workspace.name), notice: "Site unpublished."
  end

  # JSONL replay: the append-only log of every operation.
  def replay
    lines = @workspace.operations.order(:seq).map { |o|
      JSON.generate({ type: "op", sequence: o.seq, actor: o.actor,
                      op: { kind: o.kind, node: o.node, value: o.payload } })
    }
    send_data lines.join("\n") + "\n",
              filename: "#{@workspace.name}-replay.jsonl",
              type: "application/x-ndjson",
              disposition: "attachment"
  end

  private

  def set_workspace
    @workspace = Workspace.find_by!(name: params[:name] || params[:id])
  end

  def require_workspace_access
    return if @workspace.user_id == current_user.id
    # Also allow token-based access to open workspaces
    if @workspace.token_digest.blank?
      return
    end
    render plain: "forbidden", status: :forbidden
  end

  def workspace_create_params
    params.require(:workspace).permit(:name, :token, :max_capacity, :target, :headline, :body_text)
  end

  def workspace_update_params
    params.require(:workspace).permit(:token, :max_capacity, :target, :headline, :body_text)
  end
end
