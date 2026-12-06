defmodule UnoGameWeb.JuegoLive do # conecta el juego con la interfaz web, recibe los eventos de los jugadores y los envia al servidor del juego, y recibe las actualizaciones del estado del juego y las envia a la interfaz web
  use UnoGameWeb, :live_view

  @teclas_poder ~w(c v b n m x z C V B N M X Z)

  @impl true
  def mount(%{"sala_id" => sala_id} = params, _session, socket) do # recibe datos de la url, saca el id de la sala, el nombre y el modo del juego
    nombre = String.trim(params["nombre"] || "")
    modo = if params["modo"] == "no_mercy", do: :no_mercy, else: :normal

    if nombre == "" do # lee el nombre del jugador de la url, si no hay nombre, devuelve un error y redirige a la página principal
      {:ok,
       socket
       |> put_flash(:error, "Ingresa tu nombre para entrar a la sala.")
       |> push_navigate(to: ~p"/?#{[sala: sala_id, modo: params["modo"]]}")}
    else
      if connected?(socket) do # si es que si hay nombre, lo unes para que reciba los avisos de esta sala
        Phoenix.PubSub.subscribe(UnoGame.PubSub, "juego:#{sala_id}")
      end

      {:ok, _pid} = JuegoServer.obtener_o_crear(sala_id, modo) # si no existe la crea con el modo o reutiliza la sala

      case JuegoServer.unirse(sala_id, nombre) do # le pide a la sala agregar al jugador en donde hay tres casos
        {:ok, estado} ->
          mi_jugador = Enum.find(estado.jugadores, fn j -> j.nombre == nombre end) # recorre la lista de jugadores y devuelve el que coincida con el tuyo

          {:ok,
           assign(socket, # guarda datos en el socket para usarlo en la web
             sala_id: sala_id,
             estado: estado,
             nombre: nombre,
             mi_id: mi_jugador.id,
             carta_pendiente: nil,
             objetivo_pendiente: nil
           )}

        {:error, :partida_ya_iniciada} -> # error y regresa al inicio
          {:ok,
           socket
           |> put_flash(:error, "La partida en '#{sala_id}' ya está en curso.")
           |> push_navigate(to: ~p"/")}

        {:error, :sala_llena} -> # sala llena, error y regresa al inicio
          {:ok,
           socket
           |> put_flash(:error, "La sala '#{sala_id}' ya está llena (máximo 10 jugadores).")
           |> push_navigate(to: ~p"/")}
      end
    end
  end

  @impl true # los handle_event llaman a JuegoServer con el id de la sala y el id del jugador
  def handle_event("iniciar_partida", _params, socket) do
    case JuegoServer.iniciar_partida(socket.assigns.sala_id) do
      {:ok, _estado} -> {:noreply, clear_flash(socket)} # solo limpia errores pasados para iniciar la partida
      {:error, razon} -> {:noreply, put_flash(socket, :error, "No se pudo iniciar (#{razon})")}
    end
  end

  @impl true
  def handle_event("reiniciar_partida", _params, socket) do
    case JuegoServer.reiniciar_partida(socket.assigns.sala_id) do
      {:ok, _estado} ->
        {:noreply, socket |> assign(carta_pendiente: nil, objetivo_pendiente: nil) |> clear_flash()}

      {:error, razon} ->
        {:noreply, put_flash(socket, :error, "No se pudo reiniciar (#{razon})")}
    end
  end

  @impl true
  def handle_event("gritar_uno", _params, socket) do
    case JuegoServer.gritar_uno(socket.assigns.sala_id, socket.assigns.mi_id) do
      {:ok, _estado} -> {:noreply, put_flash(socket, :info, "¡Gritaste UNO!")}
      {:error, _razon} -> {:noreply, socket}
    end
  end

  @impl true
  def handle_event("acusar_uno", %{"id" => acusado_str}, socket) do
    acusado_id = String.to_integer(acusado_str) # recibe el id del jugador acusado en string y lo convertimos a int

    case JuegoServer.acusar_uno(socket.assigns.sala_id, socket.assigns.mi_id, acusado_id) do # llama a acusar de JuegoServer con tu id mas el del acusado
      {:ok, _estado} ->
        {:noreply, put_flash(socket, :info, "¡Penalización aplicada (+2 cartas)!")}

      {:error, _razon} ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("jugar_carta", %{"indice" => idx_str}, socket) do # envía la posición de la carta en tu mano
    idx = String.to_integer(idx_str)
    estado = socket.assigns.estado
    jugador = Enum.at(estado.jugadores, socket.assigns.mi_id)
    carta = Enum.at(jugador.mano, idx)

    cond do
      carta.color == :ninguno ->
        {:noreply, assign(socket, carta_pendiente: idx, objetivo_pendiente: nil)}

      estado.modo == :no_mercy and carta.valor == 7 ->
        {:noreply, assign(socket, objetivo_pendiente: idx, carta_pendiente: nil)}

      true ->
        ejecutar_jugada(socket, carta, nil)
    end
  end

  @impl true
  def handle_event("elegir_color", %{"color" => color_str}, socket) # si se pulsa un color
      when color_str in ["rojo", "azul", "verde", "amarillo"] do
    color = String.to_existing_atom(color_str)
    jugador = Enum.at(socket.assigns.estado.jugadores, socket.assigns.mi_id)
    carta = Enum.at(jugador.mano, socket.assigns.carta_pendiente) # recupera la carta

    ejecutar_jugada(socket, carta, color: color)
  end

  @impl true
  def handle_event("elegir_objetivo", %{"id" => objetivo_str}, socket) do # elige rival para intercambiar mano con el 7
    objetivo_id = String.to_integer(objetivo_str)
    jugador = Enum.at(socket.assigns.estado.jugadores, socket.assigns.mi_id)
    carta = Enum.at(jugador.mano, socket.assigns.objetivo_pendiente)

    ejecutar_jugada(socket, carta, objetivo: objetivo_id)
  end

  @impl true
  def handle_event("cancelar_color", _params, socket) do # cancelas el color o el objetivo, las opciones desaparecen
    {:noreply, assign(socket, carta_pendiente: nil, objetivo_pendiente: nil)}
  end

  @impl true
  def handle_event("robar_carta", _params, socket) do # simple solo pide algo y muestra error si fallara
    case JuegoServer.robar_carta(socket.assigns.sala_id, socket.assigns.mi_id) do
      {:ok, _nuevo_estado} ->
        {:noreply, socket |> assign(carta_pendiente: nil, objetivo_pendiente: nil) |> clear_flash()}

      {:error, razon} ->
        {:noreply, put_flash(socket, :error, "No puedes robar (#{razon})")}
    end
  end

  defp ejecutar_jugada(socket, carta, opts) do # ayudante que llama a jugar_carta de JuegoServer y limpia pendientes
    case JuegoServer.jugar_carta(socket.assigns.sala_id, socket.assigns.mi_id, carta, opts) do
      {:ok, _nuevo_estado} ->
        {:noreply, socket |> assign(carta_pendiente: nil, objetivo_pendiente: nil) |> clear_flash()}

      {:error, razon} ->
        {:noreply,
         socket
         |> assign(carta_pendiente: nil, objetivo_pendiente: nil)
         |> put_flash(:error, "Jugada inválida (#{razon})")}
    end
  end

  @impl true
  def handle_event("atajo", %{"key" => key}, socket) when key in @teclas_poder do
    usar_poder(socket, poder_de_tecla(String.downcase(key)))
  end

  @impl true
  def handle_event("atajo", %{"key" => key}, socket) do
    a = socket.assigns
    mi_turno? = es_mi_turno?(a.estado, a.mi_id)
    en_espera? = a.estado.fase == :esperando
    key = String.downcase(key)

    case {a.carta_pendiente, a.objetivo_pendiente, key} do
      # Selector de color abierto: 1-4 eligen color, Escape cancela
      {pend, _, "escape"} when pend != nil ->
        handle_event("cancelar_color", %{}, socket)

      {pend, _, k} when pend != nil and k in ["1", "2", "3", "4"] ->
        color = Enum.at(["rojo", "azul", "verde", "amarillo"], String.to_integer(k) - 1)
        handle_event("elegir_color", %{"color" => color}, socket)

      {pend, _, _} when pend != nil ->
        {:noreply, socket}

      # Selector de objetivo abierto (7 en No Mercy): 1-9 eligen rival activo, Escape cancela
      {_, obj, "escape"} when obj != nil ->
        handle_event("cancelar_color", %{}, socket)

      {_, obj, k} when obj != nil and k in ~w(1 2 3 4 5 6 7 8 9) ->
        rivales =
          Enum.filter(a.estado.jugadores, fn j -> j.id != a.mi_id and length(j.mano) > 0 end)

        case Enum.at(rivales, String.to_integer(k) - 1) do
          nil -> {:noreply, socket}
          rival -> handle_event("elegir_objetivo", %{"id" => Integer.to_string(rival.id)}, socket)
        end

      {_, obj, _} when obj != nil ->
        {:noreply, socket}

      # Sala de espera: Enter inicia la partida
      {nil, nil, "enter"} when en_espera? ->
        handle_event("iniciar_partida", %{}, socket)

      # U = gritar UNO
      {nil, nil, "u"} ->
        handle_event("gritar_uno", %{}, socket)

      # D = robar carta
      {nil, nil, "d"} when mi_turno? ->
        handle_event("robar_carta", %{}, socket)

      # 1-9 = jugar esa carta de tu mano
      {nil, nil, k} when mi_turno? and k in ~w(1 2 3 4 5 6 7 8 9) ->
        idx = String.to_integer(k) - 1
        jugador = Enum.at(a.estado.jugadores, a.mi_id)

        if idx < length(jugador.mano) do
          handle_event("jugar_carta", %{"indice" => Integer.to_string(idx)}, socket)
        else
          {:noreply, socket}
        end

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("atajo", _params, socket), do: {:noreply, socket}

  defp poder_de_tecla("c"), do: :comodin
  defp poder_de_tecla("v"), do: :mas_cuatro
  defp poder_de_tecla("b"), do: :mas_dos
  defp poder_de_tecla("n"), do: :salto
  defp poder_de_tecla("m"), do: :reversa
  defp poder_de_tecla("x"), do: :descartar
  defp poder_de_tecla("z"), do: :quedar_uno

  defp usar_poder(socket, poder) do
    case JuegoServer.usar_poder(socket.assigns.sala_id, socket.assigns.mi_id, poder) do
      {:ok, _estado} ->
        {:noreply, put_flash(socket, :info, "¡Poder usado: #{poder}!")}

      {:error, razon} ->
        {:noreply, put_flash(socket, :error, "No puedes usar ese poder (#{razon})")}
    end
  end

  @impl true
  def handle_info({:actualizacion_juego, nuevo_estado}, socket) do # actualiza la vista de cada jugador aqui llega el mensaje de broadcast
    {:noreply, assign(socket, estado: nuevo_estado)}
  end

  # Estilos y etiquetas visuales para cada carta

  def color_carta(:ninguno), do: "bg-gradient-to-br from-slate-900 via-purple-950 to-slate-900 text-white border-amber-400"

  def subtitulo_carta(:salto), do: "SALTO"
  def subtitulo_carta(:reversa), do: "REVERSA"
  def subtitulo_carta(:mas_dos), do: "ROBA 2"
  def subtitulo_carta(:mas_cuatro), do: "COMODÍN +4"
  def subtitulo_carta(:mas_seis), do: "COMODÍN +6"
  def subtitulo_carta(:mas_diez), do: "COMODÍN +10"
  def subtitulo_carta(:cambio_color), do: "COLOR"
  def subtitulo_carta(7), do: "CAMBIA MANO"
  def subtitulo_carta(0), do: "ROTA MANOS"
  def subtitulo_carta(_), do: nil

  attr :carta, :map, required: true
  attr :class, :string, default: nil

  def carta(assigns) do
    ~H"""
    <div class={[
      "rounded-lg sm:rounded-xl bg-stone-100 p-1 sm:p-1.5 shadow-lg shadow-black/50 select-none",
      @class
    ]}>
      <div class={[
        "h-full w-full rounded-md sm:rounded-lg overflow-hidden relative grid place-items-center",
        color_bg(@carta.color)
      ]}>
        <div class={[
          "col-start-1 row-start-1 w-[80%] h-[62%] rounded-[50%] rotate-[-25deg]",
          color_ovalo(@carta.color)
        ]}>
        </div>

        <span class={[
          "col-start-1 row-start-1 relative z-10 font-serif font-black leading-none",
          if(@carta.valor == :mas_diez, do: "text-xl sm:text-3xl", else: "text-2xl sm:text-4xl"),
          color_text(@carta.color)
        ]}>
          <%= etiqueta_carta(@carta.valor) %>
        </span>

        <span class={[
          "absolute top-0.5 left-1 sm:top-1 sm:left-1.5 font-serif font-bold text-[9px] sm:text-xs",
          color_esquina(@carta.color)
        ]}>
          <%= etiqueta_carta(@carta.valor) %>
        </span>
        <span class={[
          "absolute bottom-0.5 right-1 sm:bottom-1 sm:right-1.5 rotate-180 font-serif font-bold text-[9px] sm:text-xs",
          color_esquina(@carta.color)
        ]}>
          <%= etiqueta_carta(@carta.valor) %>
        </span>
      </div>
    </div>
    """
  end

  attr :class, :string, default: nil

  def mazo(assigns) do
    ~H"""
    <div class={[
      "rounded-lg sm:rounded-xl bg-stone-100 p-1 sm:p-1.5 shadow-lg shadow-black/50 select-none",
      @class
    ]}>
      <div class="h-full w-full rounded-md sm:rounded-lg bg-stone-900 grid place-items-center overflow-hidden">
        <div class="w-[80%] h-[62%] rounded-[50%] bg-amber-500 rotate-[-25deg] grid place-items-center">
          <span class="rotate-[25deg] font-serif font-black text-sm sm:text-lg tracking-wider text-stone-900">
            UNO
          </span>
        </div>
      </div>
    </div>
    """
  end

  # ---------- Helpers ----------

  def etiqueta_carta(:salto), do: "Ø"
  def etiqueta_carta(:reversa), do: "⇄"
  def etiqueta_carta(:mas_dos), do: "+2"
  def etiqueta_carta(:mas_cuatro), do: "+4"
  def etiqueta_carta(:mas_seis), do: "+6"
  def etiqueta_carta(:mas_diez), do: "+10"
  def etiqueta_carta(:cambio_color), do: " "
  def etiqueta_carta(n) when is_integer(n), do: Integer.to_string(n)
  def etiqueta_carta(otro), do: to_string(otro)

  def color_bg(:rojo), do: "bg-red-600"
  def color_bg(:azul), do: "bg-blue-600"
  def color_bg(:verde), do: "bg-green-600"
  def color_bg(:amarillo), do: "bg-yellow-400"
  def color_bg(_), do: "bg-stone-900"

  def color_ovalo(:ninguno),
    do: "bg-[conic-gradient(#dc2626_0_25%,#2563eb_0_50%,#16a34a_0_75%,#facc15_0)]"

  def color_ovalo(_), do: "bg-stone-100"

  def color_text(:rojo), do: "text-red-600"
  def color_text(:azul), do: "text-blue-600"
  def color_text(:verde), do: "text-green-600"
  def color_text(:amarillo), do: "text-yellow-500"
  def color_text(_), do: "text-white [text-shadow:1px_1px_0_#000]"

  def color_esquina(:amarillo), do: "text-stone-900"
  def color_esquina(_), do: "text-white"

  def es_mi_turno?(estado, mi_id), do: estado.turno == mi_id and estado.fase == :jugando
end
