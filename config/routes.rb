Rails.application.routes.draw do
  # ActionCable WebSocket endpoint
  mount ActionCable.server => "/cable"

  # Health endpoint (capacity + room count)
  get "/health", to: "health#show"

  # Public landing page
  root "pages#home"

  # Auth
  get "/signup", to: "users#new"
  post "/signup", to: "users#create"
  get "/login", to: "sessions#new"
  post "/login", to: "sessions#create"
  delete "/logout", to: "sessions#destroy"
  get "/logout", to: "sessions#destroy"

  # Dashboard
  get "/dashboard", to: "dashboard#show"

  # Public sites
  get "/sites/:name", to: "sites#show", as: :site
  get "/sites/:name/:slug", to: "sites#show"

  # Workspace resources
  resources :workspaces, param: :name, only: [:new, :create, :show, :update, :destroy] do
    member do
      # Publishing
      post :publish
      delete :unpublish
      get :unpublish
      # Target exports
      get :export
      # JSONL replay download
      get :replay
    end
  end
end
