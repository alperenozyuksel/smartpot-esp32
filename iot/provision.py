"""Configure a connected ESP32 locally. No Wi-Fi password is written to disk."""
import sys
import time
from pathlib import Path
import tkinter as tk
from tkinter import ttk
import serial


def encode(ssid, password, folder):
    fields = [ssid.encode(), password.encode(), *(folder.joinpath(name).read_bytes().strip()
              for name in ('endpoint','token','ca.crt'))]
    if not 1 <= len(fields[0]) <= 32 or not 8 <= len(fields[1]) <= 63:
        raise ValueError('SSID veya parola uzunluğu geçersiz.')
    if any(b'\0' in x for x in fields) or not fields[2].startswith(b'https://'):
        raise ValueError('Ağ ayarları geçersiz.')
    return ('IOT1 '+','.join(x.hex() for x in fields)+'\n').encode()


def send(port, data):
    with serial.Serial(None, 115200, timeout=.4, write_timeout=4) as uart:
        uart.dtr = uart.rts = False
        uart.port = port
        uart.open()
        end = time.monotonic()+18
        while time.monotonic()<end:
            line = uart.readline()
            if line.startswith(b'#') and b'flags=' in line and b'ADC=' in line:
                break
        else:
            raise RuntimeError('SmartPot yazılımı yanıt vermedi.')
        for offset in range(0, len(data), 256):
            uart.write(data[offset:offset+256])
            time.sleep(.04)
        end = time.monotonic()+8
        while time.monotonic()<end:
            line = uart.readline()
            if line.startswith(b'IOT1 saved'):
                uart.rts = True
                time.sleep(.25)
                uart.rts = False
                return
            if line.startswith(b'IOT1 rejected'):
                break
        raise RuntimeError('Kart ayarları doğrulamadı.')


def main(port,folder):
    root=tk.Tk()
    root.title('SmartPot · Wi-Fi')
    root.resizable(False,False)
    frame=ttk.Frame(root,padding=24)
    frame.pack()
    ttk.Label(frame,text='SmartPot  /  2,4 GHz Wi-Fi',font=('Segoe UI',16,'bold')).pack(anchor='w')
    ttk.Label(frame,text='Bilgiler yalnızca USB üzerinden ESP32’ye kaydedilir.').pack(anchor='w',pady=8)
    ttk.Label(frame,text='Ağ adı (SSID)').pack(anchor='w')
    name=ttk.Entry(frame,width=48)
    name.pack(fill='x',pady=5)
    ttk.Label(frame,text='Wi-Fi parolası').pack(anchor='w')
    password=ttk.Entry(frame,width=48,show='*')
    password.pack(fill='x',pady=5)
    status=ttk.Label(frame,text='Pompa beslemesini kapalı tut. BOOT’a basma.')
    status.pack(anchor='w',pady=8)

    def save():
        button.config(state='disabled')
        status.config(text='Kart kontrol ediliyor…')
        root.update_idletasks()
        try:
            send(port,encode(name.get(),password.get(),folder))
        except (ValueError, RuntimeError) as exc:
            status.config(text=str(exc))
        except OSError:
            status.config(text='Seri portu ve ayar dosyalarını kontrol et.')
        else:
            password.delete(0,tk.END)
            status.config(text='Kaydedildi. ESP32 yeniden başlatılıyor.')
            root.after(2000,root.destroy)
            return
        button.config(state='normal')
    button=ttk.Button(frame,text='ESP32’ye kaydet',command=save)
    button.pack(fill='x',pady=4)
    name.focus()
    root.mainloop()


if __name__=='__main__':
    main(sys.argv[1],Path(sys.argv[2]))
