Rails.application.routes.draw do
  root "leaderboard#index"

  get "up" => "rails/health#show", as: :rails_health_check
  get "sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: :xml }

  get "listings/lookup", to: "listings#lookup", as: :lookup_listing
  post "listings/existing", to: "listings#raise_existing", as: :raise_existing_listing
  resources :listings, only: %i[new create show], param: :slug
  get "go/:slug", to: "listings#go", as: :go
  get "logos/:slug", to: "logos#show", as: :logo

  resources :payments, only: %i[show update], param: :token
  post "payments/:token/card", to: "payments#card", as: :card_payment
  post "webhooks/paddle", to: "webhooks/paddle#create", as: :paddle_webhook

  get "manage/:token", to: "manage#show", as: :manage
  post "manage/:token/raise", to: "manage#raise_bid", as: :manage_raise

  get "rules", to: "pages#rules"
  get "faq", to: "pages#faq"
  get "terms", to: "pages#terms"
  get "pricing", to: "pages#pricing"
  get "privacy", to: "pages#privacy"
  get "refunds", to: "pages#refunds"
  get "service-policy", to: "pages#service", as: :service_policy
  get "contact", to: "pages#contact"
  get "traffic", to: "traffic#index"

  namespace :admin do
    root "payments#index"
    get "login", to: "sessions#new", as: :login
    post "login", to: "sessions#create"
    delete "logout", to: "sessions#destroy", as: :logout
    get "analytics", to: "analytics#index"
    resources :payments, only: :index do
      member do
        patch :approve
        patch :reject
      end
    end
    resources :listings, only: %i[index destroy] do
      member do
        patch :hide
        patch :unhide
      end
    end
  end
end
