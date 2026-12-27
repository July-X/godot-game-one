package com.godot.game.harmony;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothManager;
import android.bluetooth.BluetoothServerSocket;
import android.bluetooth.BluetoothSocket;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.util.Log;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.Closeable;
import java.io.IOException;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;

/** Paired devices only. No discovery, location, network sockets or unencrypted fallback. */
@SuppressLint("MissingPermission") // radioAccess checks CONNECT; each operation also handles revocation.
public final class FlightRadioPlugin extends GodotPlugin {
    private static final String TAG = "FlightRadio";
    private static final UUID SERVICE = UUID.fromString("da54bd5c-2ee8-40cd-8b91-2aba449ef9cb");
    private static final int REQUEST_CONNECT = 7416;
    private static final byte[] EMPTY = new byte[0];
    private volatile boolean asking;
    private volatile Session current;
    private int serial;

    public FlightRadioPlugin(Godot godot) { super(godot); }
    @Override public String getPluginName() { return TAG; }

    private BluetoothAdapter adapter() {
        Activity activity = getActivity();
        if (activity == null) return null;
        BluetoothManager manager = (BluetoothManager) activity.getSystemService(Context.BLUETOOTH_SERVICE);
        return manager == null ? null : manager.getAdapter();
    }

    @UsedByGodot public String radioAccess(boolean request) {
        Activity activity = getActivity();
        if (activity == null) return "missing";
        try {
            BluetoothAdapter adapter = adapter();
            if (adapter == null) return "missing";
            if (Build.VERSION.SDK_INT >= 31 && activity.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)
                    != PackageManager.PERMISSION_GRANTED) {
                if (asking) return "asking";
                if (!request) return "denied";
                asking = true;
                activity.runOnUiThread(() -> {
                    try {
                        activity.requestPermissions(new String[]{Manifest.permission.BLUETOOTH_CONNECT}, REQUEST_CONNECT);
                    } catch (RuntimeException error) {
                        asking = false;
                        Log.w(TAG, "Permission prompt unavailable", error);
                    }
                });
                return "asking";
            }
            return adapter.isEnabled() ? "ready" : "disabled";
        } catch (SecurityException revoked) {
            return "denied";
        }
    }

    @Override public void onMainRequestPermissionsResult(int request, String[] permissions, int[] results) {
        if (request == REQUEST_CONNECT) asking = false;
    }

    @UsedByGodot public boolean radioSettings(boolean permissions) {
        Activity activity = getActivity();
        if (activity == null) return false;
        Intent intent = permissions
                ? new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + activity.getPackageName()))
                : new Intent(Settings.ACTION_BLUETOOTH_SETTINGS);
        try {
            activity.startActivity(intent);
            return true;
        } catch (RuntimeException error) {
            Log.w(TAG, "Cannot open system settings", error);
            return false;
        }
    }

    @UsedByGodot public String radioLocalLabel() {
        try {
            BluetoothAdapter adapter = adapter();
            String name = adapter == null ? null : adapter.getName();
            return name == null ? "" : name;
        } catch (SecurityException revoked) {
            return "";
        }
    }

    @UsedByGodot public String radioDevices() {
        JSONArray devices = new JSONArray();
        try {
            BluetoothAdapter adapter = adapter();
            if (adapter == null || !adapter.isEnabled()) return "";
            for (BluetoothDevice device : adapter.getBondedDevices()) {
                if (device.getType() == BluetoothDevice.DEVICE_TYPE_LE) continue;
                devices.put(new JSONObject().put("id", device.getAddress()).put("name", label(device)));
            }
            return devices.toString();
        } catch (SecurityException | JSONException error) {
            Log.w(TAG, "Cannot list paired devices", error);
            return "";
        }
    }

    private static String label(BluetoothDevice device) {
        String name = device.getName();
        return name == null || name.trim().isEmpty() ? "蓝牙设备" : name;
    }

    /** A new session invalidates callbacks, packets and delayed closes from the previous peer. */
    @UsedByGodot public synchronized int beginRadio(boolean host, String partner) {
        if (!"ready".equals(radioAccess(false))) return 0;
        BluetoothAdapter adapter = adapter();
        if (adapter == null) return 0;
        if (current != null) current.cancel();
        Session session = new Session(++serial);
        current = session;
        new Thread(() -> session.open(adapter, host, partner), "FlightRadio-RX").start();
        return session.id;
    }

    @UsedByGodot public synchronized void endRadio(int id) {
        if (current != null && current.id == id) {
            current.cancel();
            current = null;
        }
    }

    @Override public synchronized void onMainDestroy() {
        if (current != null) endRadio(current.id);
    }

    @UsedByGodot public String radioState(int id) {
        Session session = current;
        return session != null && session.id == id ? session.state : "closed";
    }

    @UsedByGodot public String radioPartner(int id) {
        Session session = current;
        return session != null && session.id == id ? session.partner : "";
    }

    @UsedByGodot public String radioLabel(int id) {
        Session session = current;
        return session != null && session.id == id ? session.label : "";
    }

    @UsedByGodot public byte[] radioRead(int id) {
        Session session = current;
        if (session == null || session.id != id || session.channel == null) return EMPTY;
        byte[] packet = session.channel.poll();
        return packet != null ? packet : EMPTY;
    }

    @UsedByGodot public boolean radioWrite(int id, byte[] packet) {
        Session session = current;
        return session != null && session.id == id && session.channel != null && session.channel.send(packet);
    }

    private static final class Session {
        final int id;
        volatile String state = "opening";
        volatile String partner = "";
        volatile String label = "";
        volatile FlightChannel channel;
        private volatile boolean cancelled;
        private Closeable blocking;

        Session(int id) { this.id = id; }

        // Cancellation also unblocks accept(), connect() and readFully().
        synchronized void cancel() {
            cancelled = true;
            state = "closed";
            if (blocking != null) {
                try {
                    blocking.close();
                } catch (IOException error) {
                    Log.w(TAG, "Closing Bluetooth link", error);
                }
                blocking = null;
            }
        }

        private synchronized void track(Closeable resource) throws IOException {
            if (cancelled) {
                resource.close();
                throw new IOException("Session cancelled");
            }
            blocking = resource;
        }

        private BluetoothSocket accept(BluetoothAdapter adapter, String expected) throws IOException {
            Set<String> allowed = new HashSet<>();
            for (BluetoothDevice device : adapter.getBondedDevices()) {
                if (expected.isEmpty() || device.getAddress().equals(expected)) allowed.add(device.getAddress());
            }
            try (BluetoothServerSocket listener = adapter.listenUsingRfcommWithServiceRecord("Starflight", SERVICE)) {
                track(listener);
                state = "listening";
                while (!cancelled) {
                    BluetoothSocket socket = listener.accept();
                    boolean accepted = false;
                    try {
                        BluetoothDevice remote = socket.getRemoteDevice();
                        if (allowed.contains(remote.getAddress()) && remote.getBondState() == BluetoothDevice.BOND_BONDED) {
                            track(socket);
                            accepted = true;
                            return socket;
                        }
                    } finally {
                        // A permission change during bond validation must not leave an unowned socket.
                        if (!accepted) socket.close();
                    }
                }
            }
            throw new IOException("Listener cancelled");
        }

        private BluetoothSocket connect(BluetoothAdapter adapter, String address) throws IOException {
            BluetoothDevice device = adapter.getRemoteDevice(address);
            if (device.getBondState() != BluetoothDevice.BOND_BONDED) throw new IOException("Pairing required");
            BluetoothSocket socket = device.createRfcommSocketToServiceRecord(SERVICE);
            track(socket);
            socket.connect();
            return socket;
        }

        void open(BluetoothAdapter adapter, boolean host, String expected) {
            String result = "closed";
            try (BluetoothSocket socket = host ? accept(adapter, expected) : connect(adapter, expected)) {
                partner = socket.getRemoteDevice().getAddress();
                label = label(socket.getRemoteDevice());
                FlightChannel pipe = new FlightChannel(socket, socket.getOutputStream());
                track(pipe);
                channel = pipe;
                state = "connected";
                pipe.receive(socket.getInputStream());
            } catch (SecurityException error) {
                result = "denied";
            } catch (IOException | RuntimeException error) {
                if (!cancelled) Log.i(TAG, "Bluetooth link ended: " + error.getClass().getSimpleName());
            } finally {
                synchronized (this) {
                    if (blocking != null) cancel();
                    state = result;
                }
            }
        }
    }
}
