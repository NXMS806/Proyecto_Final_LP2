defmodule UnoGame.Application do # controla el arranque
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      UnoGameWeb.Telemetry, #monitorepo de phoenix
      {DNSCluster, query: Application.get_env(:uno_game, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: UnoGame.PubSub},#sistema de broadcast el cual uando procesar cambio y juegl live mount sin esto falalrían
      {Registry, keys: :unique, name: UnoGame.SalaRegistry}, #directorio de nombre de proceso
      {DynamicSupervisor, strategy: :one_for_one, name: UnoGame.SalaSupervisor}, #supervisor para procesos
      UnoGameWeb.Endpoint #recibe las conexiones web
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: UnoGame.Supervisor] #que hace cuando un hijo se cae
    Supervisor.start_link(children, opts)#convierte todo lo anterior en procesos reales
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    UnoGameWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
