defmodule UnoGame.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      UnoGameWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:uno_game, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: UnoGame.PubSub},
      {Registry, keys: :unique, name: UnoGame.SalaRegistry},
      {DynamicSupervisor, strategy: :one_for_one, name: UnoGame.SalaSupervisor},
      UnoGameWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: UnoGame.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    UnoGameWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
