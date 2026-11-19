defmodule UnoGameWeb.JuegoLive do
  use UnoGameWeb, :live_view

  @impl true
  def mount(%{"sala_id" => sala_id} = params, _session, socket) do
    nombre = String.trim(params["nombre"] || "")

    if nombre == "" do
      {:ok,
       socket
       |> put_flash(:error, "Ingresa tu nombre para entrar a la sala.")
       |> push_navigate(to: ~p"/?#{[sala: sala_id]}")}
    else
      if connected?(socket) do
        Phoenix.PubSub.subscribe(UnoGame.PubSub, "juego:#{sala_id}")
      end

      {:ok, _pid} = JuegoServer.obtener_o_crear(sala_id)

      case JuegoServer.unirse(sala_id, nombre) do
        {:ok, estado} ->
          mi_jugador = Enum.find(estado.jugadores, fn j -> j.nombre == nombre end)

          {:ok,
           assign(socket,
             sala_id: sala_id,
             estado: estado,
             nombre: nombre,
             mi_id: mi_jugador.id,
             carta_pendiente: nil
           )}

        {:error, :partida_ya_iniciada} ->
          {:ok,
           socket
           |> put_flash(:error, "La partida en '#{sala_id}' ya está en curso.")
           |> push_navigate(to: ~p"/")}

        {:error, :sala_llena} ->
          {:ok,
           socket
           |> put_flash(:error, "La sala '#{sala_id}' ya está llena (máximo 4 jugadores).")
           |> push_navigate(to: ~p"/")}
      end
    end
  end

  @impl true
  def handle_event("iniciar_partida", _params, socket) do
    case JuegoServer.iniciar_partida(socket.assigns.sala_id) do
      {:ok, _estado} -> {:noreply, clear_flash(socket)}
      {:error, razon} -> {:noreply, put_flash(socket, :error, "No se pudo iniciar (#{razon})")}
    end
  end

  @impl true
  def handle_event("reiniciar_partida", _params, socket) do
    case JuegoServer.reiniciar_partida(socket.assigns.sala_id) do
      {:ok, _estado} -> {:noreply, socket |> assign(carta_pendiente: nil) |> clear_flash()}
      {:error, razon} -> {:noreply, put_flash(socket, :error, "No se pudo reiniciar (#{razon})")}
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
    acusado_id = String.to_integer(acusado_str)

    case JuegoServer.acusar_uno(socket.assigns.sala_id, socket.assigns.mi_id, acusado_id) do
      {:ok, _estado} ->
        {:noreply, put_flash(socket, :info, "¡Penalización aplicada (+2 cartas)!")}

      {:error, _razon} ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("jugar_carta", %{"indice" => idx_str}, socket) do
    idx = String.to_integer(idx_str)
    jugador = Enum.at(socket.assigns.estado.jugadores, socket.assigns.mi_id)
    carta = Enum.at(jugador.mano, idx)

    if carta.color == :ninguno do
      {:noreply, assign(socket, carta_pendiente: idx)}
    else
      ejecutar_jugada(socket, carta, nil)
    end
  end

  @impl true
  def handle_event("elegir_color", %{"color" => color_str}, socket)
      when color_str in ["rojo", "azul", "verde", "amarillo"] do
    color = String.to_existing_atom(color_str)
    jugador = Enum.at(socket.assigns.estado.jugadores, socket.assigns.mi_id)
    carta = Enum.at(jugador.mano, socket.assigns.carta_pendiente)

    ejecutar_jugada(socket, carta, color)
  end

  @impl true
  def handle_event("cancelar_color", _params, socket) do
    {:noreply, assign(socket, carta_pendiente: nil)}
  end

  @impl true
  def handle_event("robar_carta", _params, socket) do
    case JuegoServer.robar_carta(socket.assigns.sala_id, socket.assigns.mi_id) do
      {:ok, _nuevo_estado} ->
        {:noreply, socket |> assign(carta_pendiente: nil) |> clear_flash()}

      {:error, razon} ->
        {:noreply, put_flash(socket, :error, "No puedes robar (#{razon})")}
    end
  end

  defp ejecutar_jugada(socket, carta, color_elegido) do
    case JuegoServer.jugar_carta(socket.assigns.sala_id, socket.assigns.mi_id, carta, color_elegido) do
      {:ok, _nuevo_estado} ->
        {:noreply, socket |> assign(carta_pendiente: nil) |> clear_flash()}

      {:error, razon} ->
        {:noreply,
         socket
         |> assign(carta_pendiente: nil)
         |> put_flash(:error, "Jugada inválida (#{razon})")}
    end
  end

  @impl true
  def handle_info({:actualizacion_juego, nuevo_estado}, socket) do
    {:noreply, assign(socket, estado: nuevo_estado)}
  end

  # Estilos y etiquetas visuales para cada carta

  def color_carta(:ninguno), do: "bg-gradient-to-br from-slate-900 via-purple-950 to-slate-900 text-white border-amber-400"



  def subtitulo_carta(:salto), do: "SALTO"
  def subtitulo_carta(:reversa), do: "REVERSA"
  def subtitulo_carta(:mas_dos), do: "ROBA 2"
  def subtitulo_carta(:mas_cuatro), do: "COMODÍN +4"
  def subtitulo_carta(:cambio_color), do: "COLOR"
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
          "col-start-1 row-start-1 relative z-10 font-serif font-black text-2xl sm:text-4xl leading-none",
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
  def etiqueta_carta(:cambio_color), do: " "
  def etiqueta_carta(valor), do: valor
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
