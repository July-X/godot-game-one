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
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.location.LocationManager;
import android.net.Uri;
import android.os.Build;
import android.os.BatteryManager;
import android.os.Debug;
import android.os.SystemClock;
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
import java.util.UUID;

/** Foreground Bluetooth discovery and authenticated two-device transport. */
@SuppressLint("MissingPermission") // Each entry checks its own permissions and handles revocation.
public final class FlightRadioPlugin extends GodotPlugin {
    private static final String TAG = "FlightRadio";
    private static final UUID SERVICE = UUID.fromString("da54bd5c-2ee8-40cd-8b91-2aba449ef9cb");
    private static final int REQUEST_CONNECT = 7416;
    private static final int REQUEST_VISIBLE = 7417;
    private static final int VISIBLE_SECONDS = 120;
    private static final long PROMPT_TIMEOUT_MS = 60_000;
    private static final byte[] EMPTY = new byte[0];
    private volatile long permissionDeadline;
    private volatile String visibility = "hidden";
    private final NearbyDevices nearby = new NearbyDevices();
    private volatile Session current;
    private String vitals = "";
    private boolean sampling;
    private long readingSession;
    private long nextSample;
    private int serial;

    public FlightRadioPlugin(Godot godot) { super(godot); }
    @Override public String getPluginName() { return TAG; }

    private BluetoothAdapter adapter() {
        Activity activity = getActivity();
        if (activity == null) return null;
        BluetoothManager manager = (BluetoothManager) activity.getSystemService(Context.BLUETOOTH_SERVICE);
        return manager == null ? null : manager.getAdapter();
    }

    private String permission(Activity activity, boolean request, String... names) {
        if (Build.VERSION.SDK_INT < 23) return "ready";
        for (String name : names) {
            if (activity.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED) continue;
            // Some compatibility activities swallow the callback. A missing result must
            // never leave the room stuck in "waiting for permission" on subsequent visits.
            if (SystemClock.elapsedRealtime() < permissionDeadline) return "asking";
            if (!request) return "denied";
            permissionDeadline = SystemClock.elapsedRealtime() + PROMPT_TIMEOUT_MS;
            activity.runOnUiThread(() -> {
                try {
                    activity.requestPermissions(names, REQUEST_CONNECT);
                } catch (RuntimeException error) {
                    permissionDeadline = 0;
                    Log.w(TAG, "Permission prompt unavailable", error);
                }
            });
            return "asking";
        }
        return "ready";
    }

    @UsedByGodot public String radioAccess(boolean request) {
        Activity activity = getActivity();
        if (activity == null) return "missing";
        try {
            BluetoothAdapter adapter = adapter();
            if (adapter == null) return "missing";
            if (Build.VERSION.SDK_INT >= 31) {
                // An update from the paired-only build may retain CONNECT without SCAN / ADVERTISE.
                if (request) {
                    String pending = permission(activity, true, Manifest.permission.BLUETOOTH_CONNECT,
                            Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_ADVERTISE);
                    if (!"ready".equals(pending)) return pending;
                }
                String access = permission(activity, false, Manifest.permission.BLUETOOTH_CONNECT);
                if (!"ready".equals(access)) return access;
            }
            return adapter.isEnabled() ? "ready" : "disabled";
        } catch (SecurityException revoked) {
            return "denied";
        } catch (RuntimeException unavailable) {
            Log.w(TAG, "No Bluetooth service in this environment", unavailable);
            return "missing";
        }
    }

    @Override public void onMainRequestPermissionsResult(int request, String[] permissions, int[] results) {
        if (request == REQUEST_CONNECT) permissionDeadline = 0;
    }

    /** Hosts stay connectable to known partners even when discoverability is declined. */
    @UsedByGodot public String radioReveal(boolean request) {
        Activity activity = getActivity();
        if (activity == null || !"ready".equals(radioAccess(false))) return "disabled";
        if (Build.VERSION.SDK_INT >= 31) {
            String result = permission(activity, request, Manifest.permission.BLUETOOTH_ADVERTISE);
            if (!"ready".equals(result)) return result;
        }
        if (!request && "waiting".equals(visibility)) return visibility;
        visibility = "waiting";
        activity.runOnUiThread(() -> {
            try {
                Intent reveal = new Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                        .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, VISIBLE_SECONDS);
                activity.startActivityForResult(reveal, REQUEST_VISIBLE);
            } catch (RuntimeException unavailable) {
                visibility = "unavailable";
                Log.w(TAG, "System visibility prompt unavailable", unavailable);
            }
        });
        return visibility;
    }

    @Override public void onMainActivityResult(int request, int result, Intent data) {
        if (request == REQUEST_VISIBLE) visibility = result > 0 ? "visible" : "declined";
    }

    @UsedByGodot public String radioVisibility() {
        try {
            BluetoothAdapter adapter = adapter();
            if (adapter == null || !adapter.isEnabled()) return "disabled";
            if (adapter.getScanMode() == BluetoothAdapter.SCAN_MODE_CONNECTABLE_DISCOVERABLE) return "visible";
            return "visible".equals(visibility) ? "hidden" : visibility;
        } catch (RuntimeException unavailable) {
            return "unavailable";
        }
    }

    @UsedByGodot public String radioSearch(boolean request) {
        Activity activity = getActivity();
        if (activity == null || !"ready".equals(radioAccess(false))) return "disabled";
        boolean modern = Build.VERSION.SDK_INT >= 31;
        String result = permission(activity, request, modern ? Manifest.permission.BLUETOOTH_SCAN
                : Manifest.permission.ACCESS_FINE_LOCATION);
        if (!"ready".equals(result)) return !modern && "denied".equals(result) ? "location_denied" : result;
        try {
            if (!modern && Build.VERSION.SDK_INT >= 28) {
                LocationManager location = (LocationManager) activity.getSystemService(Context.LOCATION_SERVICE);
                if (location != null && !location.isLocationEnabled()) return "location_off";
            }
            return nearby.start(activity.getApplicationContext(), adapter());
        } catch (RuntimeException unavailable) {
            Log.w(TAG, "System scan unavailable", unavailable);
            return "unavailable";
        }
    }

    @UsedByGodot public String radioResults(int revision) {
        return nearby.update(revision);
    }

    @UsedByGodot public void radioStopSearch() {
        nearby.stop();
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
        } catch (RuntimeException revoked) {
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
        } catch (RuntimeException | JSONException error) {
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
        nearby.stop();
        BluetoothAdapter adapter = adapter();
        if (adapter == null) return 0;
        if (!host) {
            Activity activity = getActivity();
            try {
                if (Build.VERSION.SDK_INT < 31 || (activity != null &&
                        activity.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED)) {
                    if (adapter.isDiscovering()) adapter.cancelDiscovery();
                }
            } catch (RuntimeException unavailable) {
                Log.w(TAG, "Discovery control unavailable, keeping paired connection path", unavailable);
            }
        }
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
        nearby.stop();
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

    @UsedByGodot public int radioPendingBytes(int id, boolean outgoing) {
        Session session = current;
        FlightChannel pipe = session != null && session.id == id ? session.channel : null;
        return pipe == null ? -1 : pipe.pendingBytes(outgoing);
    }

    // PSS may stall a render frame. Return the last complete sample for this recording only.
    @UsedByGodot public synchronized String flightVitals(boolean recording) {
        if (!recording) {
            readingSession++;
            vitals = "";
            nextSample = 0;
            return vitals;
        }
        long now = SystemClock.elapsedRealtime();
        Activity activity = getActivity();
        if (activity == null || sampling || now < nextSample) return vitals;
        Context context = activity.getApplicationContext();
        long session = readingSession;
        nextSample = now + 15000;
        sampling = true;
        new Thread(() -> {
            long memory = 0;
            int temperature = -1000;
            try {
                memory = Debug.getPss();
                Intent battery = context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
                if (battery != null) temperature = battery.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, -1000);
            } catch (RuntimeException error) {
                Log.w(TAG, "Local device readings unavailable", error);
            } finally {
                // A late worker must not seed the next interval's temperature or memory peak.
                synchronized (FlightRadioPlugin.this) {
                    if (session == readingSession) vitals = memory + "," + temperature;
                    sampling = false;
                }
            }
        }, "FlightVitals").start();
        return vitals;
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
            try (BluetoothServerSocket listener = adapter.listenUsingRfcommWithServiceRecord("Starflight", SERVICE)) {
                track(listener);
                state = "listening";
                while (!cancelled) {
                    BluetoothSocket socket = listener.accept();
                    boolean accepted = false;
                    try {
                        BluetoothDevice remote = socket.getRemoteDevice();
                        // The host may have opened before first pairing. Re-check the current bond here.
                        if ((expected.isEmpty() || expected.equals(remote.getAddress()))
                                && remote.getBondState() == BluetoothDevice.BOND_BONDED) {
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

        private void pair(BluetoothDevice device) throws IOException {
            if (device.getBondState() == BluetoothDevice.BOND_BONDED) return;
            state = "pairing";
            if (device.getBondState() == BluetoothDevice.BOND_NONE && !device.createBond()
                    && device.getBondState() == BluetoothDevice.BOND_NONE) throw new IOException("Pairing unavailable");
            long started = SystemClock.elapsedRealtime();
            while (!cancelled) {
                int bond = device.getBondState();
                if (bond == BluetoothDevice.BOND_BONDED) {
                    state = "opening";
                    return;
                }
                long elapsed = SystemClock.elapsedRealtime() - started;
                if (elapsed > PROMPT_TIMEOUT_MS || (elapsed > 1500 && bond == BluetoothDevice.BOND_NONE))
                    throw new IOException("Pairing not confirmed");
                try {
                    Thread.sleep(150);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    throw new IOException("Pairing interrupted", interrupted);
                }
            }
            throw new IOException("Pairing cancelled");
        }

        private BluetoothSocket connect(BluetoothAdapter adapter, String address) throws IOException {
            BluetoothDevice device = adapter.getRemoteDevice(address);
            pair(device);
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
                if ("pairing".equals(state)) result = "unpaired";
                else if (host && "opening".equals(state)) result = "unsupported";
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
