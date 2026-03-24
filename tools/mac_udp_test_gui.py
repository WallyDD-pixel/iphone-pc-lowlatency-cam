#!/usr/bin/env python3
import socket
import struct
import threading
import time
import tkinter as tk
from tkinter import ttk, messagebox
try:
    import qrcode
    from PIL import ImageTk
except Exception:
    qrcode = None
    ImageTk = None


class UdpMonitor:
    def __init__(self):
        self.sock = None
        self.thread = None
        self.running = False
        self.total_packets = 0
        self.total_bytes = 0
        self.last_sender = "-"
        self.last_packet_ts = 0.0
        self._lock = threading.Lock()

    def start(self, listen_port: int) -> None:
        if self.running:
            return
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("0.0.0.0", listen_port))
        self.sock.settimeout(0.5)
        self.running = True
        self.thread = threading.Thread(target=self._run, daemon=True)
        self.thread.start()

    def stop(self) -> None:
        self.running = False
        if self.thread and self.thread.is_alive():
            self.thread.join(timeout=1.0)
        if self.sock:
            try:
                self.sock.close()
            except OSError:
                pass
        self.sock = None
        self.thread = None

    def reset_counters(self) -> None:
        with self._lock:
            self.total_packets = 0
            self.total_bytes = 0
            self.last_sender = "-"
            self.last_packet_ts = 0.0

    def snapshot(self):
        with self._lock:
            return {
                "total_packets": self.total_packets,
                "total_bytes": self.total_bytes,
                "last_sender": self.last_sender,
                "last_packet_ts": self.last_packet_ts,
            }

    def _run(self) -> None:
        while self.running and self.sock:
            try:
                data, addr = self.sock.recvfrom(2048)
            except socket.timeout:
                continue
            except OSError:
                break
            now = time.time()
            with self._lock:
                self.total_packets += 1
                self.total_bytes += len(data)
                self.last_sender = f"{addr[0]}:{addr[1]}"
                self.last_packet_ts = now


class App:
    def __init__(self, root: tk.Tk):
        self.root = root
        self.root.title("iPhone -> Mac UDP Test UI")
        self.monitor = UdpMonitor()
        self.prev_packets = 0
        self.prev_bytes = 0
        self.last_tick = time.time()

        self.listen_port_var = tk.StringVar(value="5000")
        self.iphone_ip_var = tk.StringVar(value="192.168.1.50")
        self.feedback_port_var = tk.StringVar(value="5001")

        self.target_bitrate_var = tk.StringVar(value="3500")
        self.target_fps_var = tk.StringVar(value="30")
        self.target_w_var = tk.StringVar(value="1280")
        self.target_h_var = tk.StringVar(value="720")
        self.loss_pct_var = tk.StringVar(value="5")
        self.rtt_ms_var = tk.StringVar(value="20")

        self.status_var = tk.StringVar(value="Arrete")
        self.rate_var = tk.StringVar(value="0 pkt/s | 0.00 Mbps")
        self.total_var = tk.StringVar(value="0 paquets | 0 bytes")
        self.sender_var = tk.StringVar(value="-")
        self.last_seen_var = tk.StringVar(value="-")
        self.qr_payload_var = tk.StringVar(value="")
        self.qr_status_var = tk.StringVar(value="")
        self.qr_image_ref = None
        self.qr_label = None

        self._build_ui()
        self.refresh_qr()
        self._tick()

    def _build_ui(self) -> None:
        frame = ttk.Frame(self.root, padding=12)
        frame.grid(sticky="nsew")
        self.root.columnconfigure(0, weight=1)
        self.root.rowconfigure(0, weight=1)

        ttk.Label(frame, text="Ecoute video UDP").grid(row=0, column=0, sticky="w")
        ttk.Entry(frame, textvariable=self.listen_port_var, width=10).grid(row=0, column=1, padx=6)
        ttk.Button(frame, text="Start", command=self.start_monitor).grid(row=0, column=2, padx=4)
        ttk.Button(frame, text="Stop", command=self.stop_monitor).grid(row=0, column=3, padx=4)
        ttk.Button(frame, text="Reset", command=self.reset_monitor).grid(row=0, column=4, padx=4)

        ttk.Label(frame, text="Status:").grid(row=1, column=0, sticky="w", pady=(8, 0))
        ttk.Label(frame, textvariable=self.status_var).grid(row=1, column=1, columnspan=4, sticky="w", pady=(8, 0))

        ttk.Label(frame, text="Debit:").grid(row=2, column=0, sticky="w")
        ttk.Label(frame, textvariable=self.rate_var).grid(row=2, column=1, columnspan=4, sticky="w")

        ttk.Label(frame, text="Total:").grid(row=3, column=0, sticky="w")
        ttk.Label(frame, textvariable=self.total_var).grid(row=3, column=1, columnspan=4, sticky="w")

        ttk.Label(frame, text="Dernier sender:").grid(row=4, column=0, sticky="w")
        ttk.Label(frame, textvariable=self.sender_var).grid(row=4, column=1, columnspan=4, sticky="w")

        ttk.Label(frame, text="Dernier paquet:").grid(row=5, column=0, sticky="w")
        ttk.Label(frame, textvariable=self.last_seen_var).grid(row=5, column=1, columnspan=4, sticky="w")

        ttk.Separator(frame, orient="horizontal").grid(row=6, column=0, columnspan=5, sticky="ew", pady=12)

        ttk.Label(frame, text="Feedback vers iPhone").grid(row=7, column=0, sticky="w")
        ttk.Label(frame, text="IP iPhone").grid(row=8, column=0, sticky="w")
        ttk.Entry(frame, textvariable=self.iphone_ip_var, width=16).grid(row=8, column=1, sticky="w")
        ttk.Label(frame, text="Port").grid(row=8, column=2, sticky="e")
        ttk.Entry(frame, textvariable=self.feedback_port_var, width=8).grid(row=8, column=3, sticky="w")

        ttk.Label(frame, text="Bitrate kbps").grid(row=9, column=0, sticky="w")
        ttk.Entry(frame, textvariable=self.target_bitrate_var, width=10).grid(row=9, column=1, sticky="w")
        ttk.Label(frame, text="FPS").grid(row=9, column=2, sticky="e")
        ttk.Entry(frame, textvariable=self.target_fps_var, width=8).grid(row=9, column=3, sticky="w")

        ttk.Label(frame, text="Width").grid(row=10, column=0, sticky="w")
        ttk.Entry(frame, textvariable=self.target_w_var, width=10).grid(row=10, column=1, sticky="w")
        ttk.Label(frame, text="Height").grid(row=10, column=2, sticky="e")
        ttk.Entry(frame, textvariable=self.target_h_var, width=8).grid(row=10, column=3, sticky="w")

        ttk.Label(frame, text="lossPct").grid(row=11, column=0, sticky="w")
        ttk.Entry(frame, textvariable=self.loss_pct_var, width=10).grid(row=11, column=1, sticky="w")
        ttk.Label(frame, text="rttMs").grid(row=11, column=2, sticky="e")
        ttk.Entry(frame, textvariable=self.rtt_ms_var, width=8).grid(row=11, column=3, sticky="w")

        ttk.Button(frame, text="Envoyer feedback", command=self.send_feedback).grid(
            row=12, column=0, columnspan=2, sticky="w", pady=(10, 0)
        )
        ttk.Button(frame, text="Preset Bon reseau", command=self.preset_good).grid(
            row=12, column=2, sticky="e", pady=(10, 0)
        )
        ttk.Button(frame, text="Preset Reseau degrade", command=self.preset_bad).grid(
            row=12, column=3, columnspan=2, sticky="w", pady=(10, 0)
        )

        ttk.Separator(frame, orient="horizontal").grid(row=13, column=0, columnspan=5, sticky="ew", pady=12)
        ttk.Label(frame, text="QR iPhone (scan direct)").grid(row=14, column=0, sticky="w")
        ttk.Button(frame, text="Rafraichir QR", command=self.refresh_qr).grid(row=14, column=1, sticky="w")
        ttk.Button(frame, text="Copier payload", command=self.copy_qr_payload).grid(row=14, column=2, sticky="w")
        ttk.Label(frame, textvariable=self.qr_payload_var).grid(row=15, column=0, columnspan=5, sticky="w")
        self.qr_label = ttk.Label(frame, text="")
        self.qr_label.grid(row=16, column=0, columnspan=5, sticky="w", pady=(6, 0))
        ttk.Label(frame, textvariable=self.qr_status_var).grid(row=17, column=0, columnspan=5, sticky="w")

    def start_monitor(self) -> None:
        try:
            listen_port = int(self.listen_port_var.get())
            if not (1 <= listen_port <= 65535):
                raise ValueError
        except ValueError:
            messagebox.showerror("Erreur", "Port d'ecoute invalide (1..65535).")
            return
        try:
            self.monitor.start(listen_port)
        except OSError as exc:
            messagebox.showerror("Erreur socket", str(exc))
            return
        self.status_var.set(f"En ecoute sur 0.0.0.0:{listen_port}")
        self.refresh_qr()

    def stop_monitor(self) -> None:
        self.monitor.stop()
        self.status_var.set("Arrete")

    def reset_monitor(self) -> None:
        self.monitor.reset_counters()
        self.prev_packets = 0
        self.prev_bytes = 0
        self.last_tick = time.time()

    def preset_good(self) -> None:
        self.target_bitrate_var.set("6000")
        self.target_fps_var.set("30")
        self.target_w_var.set("1920")
        self.target_h_var.set("1080")
        self.loss_pct_var.set("1")
        self.rtt_ms_var.set("15")

    def preset_bad(self) -> None:
        self.target_bitrate_var.set("2500")
        self.target_fps_var.set("24")
        self.target_w_var.set("1280")
        self.target_h_var.set("720")
        self.loss_pct_var.set("15")
        self.rtt_ms_var.set("80")

    def send_feedback(self) -> None:
        try:
            ip = self.iphone_ip_var.get().strip()
            port = int(self.feedback_port_var.get())
            bitrate = int(self.target_bitrate_var.get())
            fps = int(self.target_fps_var.get())
            width = int(self.target_w_var.get())
            height = int(self.target_h_var.get())
            loss = int(self.loss_pct_var.get())
            rtt = int(self.rtt_ms_var.get())
            if not (1 <= port <= 65535):
                raise ValueError("Port feedback invalide.")
            if not (0 <= loss <= 255):
                raise ValueError("lossPct doit etre 0..255.")
            if not (0 <= rtt <= 65535):
                raise ValueError("rttMs doit etre 0..65535.")
            packet = struct.pack(">iiiiBH", bitrate, fps, width, height, loss, rtt)
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            sock.sendto(packet, (ip, port))
            sock.close()
            self.status_var.set(f"Feedback envoye vers {ip}:{port}")
        except Exception as exc:
            messagebox.showerror("Erreur feedback", str(exc))

    def copy_qr_payload(self) -> None:
        payload = self.qr_payload_var.get().strip()
        if not payload:
            return
        self.root.clipboard_clear()
        self.root.clipboard_append(payload)
        self.status_var.set("Payload QR copie dans le presse-papiers")

    def _guess_local_ip(self) -> str:
        probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            probe.connect(("8.8.8.8", 80))
            ip = probe.getsockname()[0]
            if ip and not ip.startswith("127."):
                return ip
        except OSError:
            pass
        finally:
            probe.close()
        try:
            ip = socket.gethostbyname(socket.gethostname())
            if ip and not ip.startswith("127."):
                return ip
        except OSError:
            pass
        return "192.168.1.42"

    def refresh_qr(self) -> None:
        try:
            port = int(self.listen_port_var.get())
            if not (1 <= port <= 65535):
                raise ValueError
        except ValueError:
            port = 5000
        payload = f"ipcam://{self._guess_local_ip()}:{port}"
        self.qr_payload_var.set(payload)

        if qrcode is None or ImageTk is None:
            self.qr_image_ref = None
            self.qr_label.configure(text="QR indisponible (installer: pip3 install qrcode[pil])", image="")
            self.qr_status_var.set("Scanner le payload texte si besoin.")
            return

        img = qrcode.make(payload).resize((220, 220))
        self.qr_image_ref = ImageTk.PhotoImage(img)
        self.qr_label.configure(image=self.qr_image_ref, text="")
        self.qr_status_var.set("Format: ipcam://IP_DU_MAC:PORT_VIDEO")

    def _tick(self) -> None:
        now = time.time()
        snap = self.monitor.snapshot()
        dt = max(0.001, now - self.last_tick)
        dpkts = snap["total_packets"] - self.prev_packets
        dbytes = snap["total_bytes"] - self.prev_bytes
        pps = dpkts / dt
        mbps = (dbytes * 8.0 / dt) / 1_000_000.0

        self.rate_var.set(f"{pps:.0f} pkt/s | {mbps:.2f} Mbps")
        self.total_var.set(f"{snap['total_packets']} paquets | {snap['total_bytes']} bytes")
        self.sender_var.set(snap["last_sender"])
        if snap["last_packet_ts"] <= 0:
            self.last_seen_var.set("-")
        else:
            age = now - snap["last_packet_ts"]
            self.last_seen_var.set(f"il y a {age:.1f}s")

        self.prev_packets = snap["total_packets"]
        self.prev_bytes = snap["total_bytes"]
        self.last_tick = now
        self.root.after(500, self._tick)


def main() -> None:
    root = tk.Tk()
    App(root)
    root.mainloop()


if __name__ == "__main__":
    main()
