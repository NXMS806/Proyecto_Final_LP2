defmodule JuegoServer do
  use GenServer

  # --- API Cliente ---

  def iniciar(sala_id) do
    GenServer.start_link(__MODULE__, sala_id, name: via_tuple(sala_id))
  end

  def obtener_o_crear(sala_id) do
    case GenServer.whereis(via_tuple(sala_id)) do
      nil -> iniciar(sala_id)
      pid -> {:ok, pid}
    end
  end

  def unirse(sala_id, nombre) do
    GenServer.call(via_tuple(sala_id), {:unirse, nombre})
  end

  def iniciar_partida(sala_id) do
    GenServer.call(via_tuple(sala_id), :iniciar_partida)
  end

  def reiniciar_partida(sala_id) do
    GenServer.call(via_tuple(sala_id), :reiniciar_partida)
  end

  def jugar_carta(sala_id, id_jugador, carta, color_elegido \\ nil) do
    GenServer.call(via_tuple(sala_id), {:jugar_carta, id_jugador, carta, color_elegido})
  end

  def robar_carta(sala_id, id_jugador) do
    GenServer.call(via_tuple(sala_id), {:robar_carta, id_jugador})
  end

  def gritar_uno(sala_id, id_jugador) do
    GenServer.call(via_tuple(sala_id), {:gritar_uno, id_jugador})
  end

  def acusar_uno(sala_id, acusador_id, acusado_id) do
    GenServer.call(via_tuple(sala_id), {:acusar_uno, acusador_id, acusado_id})
  end

  def obtener_estado(sala_id) do
    GenServer.call(via_tuple(sala_id), :obtener_estado)
  end

  defp via_tuple(sala_id), do: {:global, {:uno, sala_id}}

  # --- Callbacks Servidor ---

  @impl true
  def init(sala_id) do
    {:ok, %{sala_id: sala_id, estado: EstadoJuego.nuevo_lobby()}}
  end

  @impl true
  def handle_call({:unirse, nombre}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.unirse_jugador(estado, nombre), sala_id, data)
  end

  @impl true
  def handle_call(:iniciar_partida, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.iniciar_partida(estado), sala_id, data)
  end

  @impl true
  def handle_call(:reiniciar_partida, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.reiniciar_partida(estado), sala_id, data)
  end

  @impl true
  def handle_call({:jugar_carta, id, carta, color_elegido}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.jugar_carta(estado, id, carta, color_elegido), sala_id, data)
  end

  @impl true
  def handle_call({:robar_carta, id}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.robar_carta(estado, id), sala_id, data)
  end

  @impl true
  def handle_call({:gritar_uno, id}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.gritar_uno(estado, id), sala_id, data)
  end

  @impl true
  def handle_call({:acusar_uno, acusador, acusado}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.acusar_uno(estado, acusador, acusado), sala_id, data)
  end

  @impl true
  def handle_call(:obtener_estado, _from, %{estado: estado} = data) do
    {:reply, estado, data}
  end

  defp procesar_cambio({:ok, estado_final}, sala_id, data) do
    Phoenix.PubSub.broadcast(UnoGame.PubSub, "juego:#{sala_id}", {:actualizacion_juego, estado_final})
    {:reply, {:ok, estado_final}, %{data | estado: estado_final}}
  end

  defp procesar_cambio({:error, razon}, _sala_id, data) do
    {:reply, {:error, razon}, data}
  end
end
