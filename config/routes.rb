Rails.application.routes.draw do
  # OmniAuth's middleware serves POST /auth/github and checks the callback before these run.
  get "/auth/github/callback" => "sessions#create"
  get "/auth/failure" => "sessions#failure"
  resource :session, only: %i[ new destroy ]

  resources :posts, only: %i[ new create show edit update ], param: :slug do
    # The publish step.
    resource :publication, only: %i[ new create ]
  end

  resources :topics, only: :show, param: :slug

  # Images for posts, see Upload.
  resources :uploads, only: :create
  get "uploads/:year/:name", to: "uploads#show", as: :upload, format: false,
    constraints: { year: /\d{4}/, name: /[0-9a-f]{32}\.(png|webp|svg)/ }

  # Admins only, see Admin::BaseController.
  namespace :admin do
    root "dashboard#show"
    resources :posts, only: [], param: :slug do
      resource :removal, only: %i[ show create destroy ]
    end
    resources :users, only: [] do
      resource :suspension, only: %i[ show create destroy ]
    end
  end

  resources :technologies do
    resources :stars, only: [ :create ]
    delete "stars/unstar", to: "stars#destroy", as: :unstar_star
  end
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  get "sitemap/sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: :xml }

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Defines the root path route ("/")
  root "technologies#index"
end
