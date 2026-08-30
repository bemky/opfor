Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  resources :managers, only: [ :new, :create, :show ], param: :sleeper_user_id
  delete "logout", to: "sessions#destroy", as: :logout

  resources :leagues, only: [ :show ], param: :sleeper_league_id do
    member do
      post :refresh
    end

    resources :teams, only: [ :index ]
    resources :free_agents, only: [ :index ]
    resources :waiver_claims, only: [ :index ] do
      collection do
        post :predict
        get "context/:roster_id", action: :context, as: :context
      end
    end
  end

  root "managers#new"
end
