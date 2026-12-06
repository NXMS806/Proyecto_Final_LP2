defmodule JuegoServer do
  use GenServer # permite crear procesos que mantiene el estado del juego y lo modifca cuando recibe mensajes, además de permitir que otros procesos se comuniquen con él

  # --- API Cliente ---

  def iniciar(sala_id, modo \\ :normal) do
    GenServer.start_link(__MODULE__, {sala_id, modo}, name: via_tuple(sala_id)) # arranca el proceso con el id de la sala y el modo de juego
  end

  def obtener_o_crear(sala_id, modo \\ :normal) do
    case GenServer.whereis(via_tuple(sala_id)) do # busca el proceso con ese nombre
      nil -> iniciar(sala_id, modo) # si no existe, lo crea con el modo elegido
      pid -> {:ok, pid} # devuelve {:ok, pid} si ya existía
    end
  end

  def unirse(sala_id, nombre) do
    GenServer.call(via_tuple(sala_id), {:unirse, nombre}) # crea el mensaje {:unirse, nombre} y lo envia al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def iniciar_partida(sala_id) do
    GenServer.call(via_tuple(sala_id), :iniciar_partida) # envia el mensaje :iniciar_partida al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def reiniciar_partida(sala_id) do
    GenServer.call(via_tuple(sala_id), :reiniciar_partida) # envia el mensaje :reiniciar_partida al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def jugar_carta(sala_id, id_jugador, carta, opts \\ nil) do
    GenServer.call(via_tuple(sala_id), {:jugar_carta, id_jugador, carta, opts}) # envía la carta y las opciones (color elegido y/o objetivo del 7)
  end

  def robar_carta(sala_id, id_jugador) do
    GenServer.call(via_tuple(sala_id), {:robar_carta, id_jugador}) # crea el mensaje {:robar_carta, id_jugador} y lo envia al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def gritar_uno(sala_id, id_jugador) do
    GenServer.call(via_tuple(sala_id), {:gritar_uno, id_jugador}) # crea el mensaje {:gritar_uno, id_jugador} y lo envia al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def acusar_uno(sala_id, acusador_id, acusado_id) do
    GenServer.call(via_tuple(sala_id), {:acusar_uno, acusador_id, acusado_id}) # crea el mensaje {:acusar_uno, acusador_id, acusado_id} y lo envia al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def obtener_estado(sala_id) do
    GenServer.call(via_tuple(sala_id), :obtener_estado) # envia el mensaje :obtener_estado al proceso con el nombre via_tuple(sala_id), espera la respuesta del proceso y la devuelve
  end

  def usar_poder(sala_id, id_jugador, poder) do
    GenServer.call(via_tuple(sala_id), {:usar_poder, id_jugador, poder})
  end

  defp via_tuple(sala_id), do: {:global, {:uno, sala_id}} # devuelve un tupla con el nombre del proceso, que es un átomo global y el id de la sala, para poder encontrar el proceso despues

  # --- Callbacks Servidor --- reciben los mensajes y deciden que hacer con ellos, modificando el estado del juego y devolviendo la respuesta al cliente

  @impl true
  def init({sala_id, modo}) do
    {:ok, %{sala_id: sala_id, estado: EstadoJuego.nuevo_lobby(modo)}} # recibe el id de la sala y el modo, y devuelve un mapa con el estado inicial del lobby
  end

  def init(sala_id) do
    {:ok, %{sala_id: sala_id, estado: EstadoJuego.nuevo_lobby(:normal)}}
  end

  @impl true
  def handle_call({:unirse, nombre}, _from, %{sala_id: sala_id, estado: estado} = data) do # recibe quien quiere unirse, el id de la sala y el estado del juego, y devuelve un mapa con el id de la sala y el estado del juego modificado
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
  def handle_call({:jugar_carta, id, carta, opts}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.jugar_carta(estado, id, carta, opts), sala_id, data)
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

  @impl true
  def handle_call({:usar_poder, id, poder}, _from, %{sala_id: sala_id, estado: estado} = data) do
    procesar_cambio(EstadoJuego.usar_poder(estado, id, poder), sala_id, data)
  end

  defp procesar_cambio({:ok, estado_final}, sala_id, data) do # mantiene a los jugadores sincronizados con el estado del juego, enviando un mensaje a todos los jugadores con el estado final del juego
    Phoenix.PubSub.broadcast(UnoGame.PubSub, "juego:#{sala_id}", {:actualizacion_juego, estado_final})
    {:reply, {:ok, estado_final}, %{data | estado: estado_final}}
  end

  defp procesar_cambio({:error, razon}, _sala_id, data) do # si hay error solo da feedback al jugador que hizo la acción, no a todos los jugadores, para que no se confundan
    {:reply, {:error, razon}, data}
  end
end
