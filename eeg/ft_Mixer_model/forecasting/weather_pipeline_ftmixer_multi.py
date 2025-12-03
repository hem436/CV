
import math
from dataclasses import dataclass
from typing import List, Optional, Tuple, Dict

import numpy as np
import pandas as pd
import torch
import torch.nn as nn
from torch.utils.data import Dataset, DataLoader
from sklearn.preprocessing import StandardScaler

REQUIRED_COLS = ["date", "meantemp", "humidity", "wind_speed", "meanpressure"]

def load_weather_csv(path: str) -> pd.DataFrame:
    df = pd.read_csv(path)
    missing = [c for c in REQUIRED_COLS if c not in df.columns]
    if missing:
        raise ValueError(f"Missing columns in CSV: {missing}")
    df["date"] = pd.to_datetime(df["date"], errors="coerce", infer_datetime_format=True)
    df = df.dropna(subset=["date"]).copy()
    df = df.sort_values("date").set_index("date")
    for c in ["meantemp", "humidity", "wind_speed", "meanpressure"]:
        df[c] = pd.to_numeric(df[c], errors="coerce")
    df = df.asfreq("D")
    cols = ["meantemp", "humidity", "wind_speed", "meanpressure"]
    df[cols] = df[cols].interpolate(limit_direction="both").ffill().bfill()
    return df

def make_supervised_sequences_multi(df: pd.DataFrame, input_cols: List[str], target_cols: List[str], lookback: int = 32, horizon: int = 1):
    values_in = df[input_cols].values.astype(np.float32)
    values_tg = df[target_cols].values.astype(np.float32)
    C = len(input_cols)
    M = len(target_cols)
    T = lookback
    N = len(df) - T - horizon + 1
    if N <= 0:
        raise ValueError(f"Not enough rows ({len(df)}) for lookback={lookback}, horizon={horizon}.")
    X = np.zeros((N, C, T), dtype=np.float32)
    y = np.zeros((N, horizon * M), dtype=np.float32)
    for i in range(N):
        X[i] = values_in[i:i+T].T
        future = values_tg[i+T:i+T+horizon]  # (H, M)
        y[i] = future.reshape(-1)
    return X, y

@dataclass
class WindowConfig:
    input_cols: List[str]
    target_cols: List[str]
    lookback: int = 32
    horizon: int = 1

class WindowedDataset(Dataset):
    def __init__(self, X: np.ndarray, y: np.ndarray):
        self.X = torch.from_numpy(X)
        self.y = torch.from_numpy(y)
    def __len__(self):
        return self.X.shape[0]
    def __getitem__(self, idx):
        return self.X[idx], self.y[idx]

@dataclass
class Scalers:
    x_scaler: StandardScaler
    y_scaler: StandardScaler

    def transform_X(self, X: np.ndarray) -> np.ndarray:
        N, C, T = X.shape
        X2d = X.transpose(0,2,1).reshape(-1, C)
        Xs2d = self.x_scaler.transform(X2d)
        return Xs2d.reshape(N, T, C).transpose(0,2,1)

    def transform_y(self, y: np.ndarray) -> np.ndarray:
        return self.y_scaler.transform(y)

    def inverse_transform_y(self, y: np.ndarray) -> np.ndarray:
        return self.y_scaler.inverse_transform(y)

def fit_scalers_multi(X_train: np.ndarray, y_train: np.ndarray) -> 'Scalers':
    N, C, T = X_train.shape
    X2d = X_train.transpose(0,2,1).reshape(-1, C)
    x_scaler = StandardScaler().fit(X2d)
    y_scaler = StandardScaler().fit(y_train)
    return Scalers(x_scaler=x_scaler, y_scaler=y_scaler)

class PreNorm(nn.Module):
    def __init__(self, dim, fn):
        super().__init__()
        self.norm = nn.GroupNorm(1, dim)
        self.fn = fn
    def forward(self, x):
        return self.fn(self.norm(x))

class TimeMixing(nn.Module):
    def __init__(self, channels: int, seq_len: int, expansion: int = 2, kernel_size: int = 5):
        super().__init__()
        padding = kernel_size // 2
        self.dw = nn.Conv1d(channels, channels, kernel_size=kernel_size, padding=padding, groups=channels)
        self.pw1 = nn.Conv1d(channels, channels*expansion, kernel_size=1)
        self.act = nn.GELU()
        self.pw2 = nn.Conv1d(channels*expansion, channels, kernel_size=1)
    def forward(self, x):
        y = self.dw(x); y = self.pw1(y); y = self.act(y); y = self.pw2(y)
        return x + y

class ChannelMixing(nn.Module):
    def __init__(self, channels: int, expansion: int = 2):
        super().__init__()
        hidden = channels * expansion
        self.net = nn.Sequential(
            nn.Conv1d(channels, hidden, kernel_size=1),
            nn.GELU(),
            nn.Conv1d(hidden, channels, kernel_size=1),
        )
    def forward(self, x):
        return x + self.net(x)

class FTMixerGN(nn.Module):
    def __init__(self, channels: int, seq_len: int, depth: int, expansion: int, kernel_size: int, out_dim: int):
        super().__init__()
        blocks = []
        for _ in range(depth):
            blocks += [
                PreNorm(channels, TimeMixing(channels, seq_len, expansion=expansion, kernel_size=kernel_size)),
                PreNorm(channels, ChannelMixing(channels, expansion=expansion)),
            ]
        self.blocks = nn.Sequential(*blocks)
        self.head = nn.Sequential(
            nn.AdaptiveAvgPool1d(1),
            nn.Flatten(),
            nn.Linear(channels, max(32, channels)),
            nn.GELU(),
            nn.Linear(max(32, channels), out_dim),
        )
    def forward(self, x):
        z = self.blocks(x)
        y = self.head(z)
        return y

@dataclass
class TrainConfig:
    batch_size: int = 32
    lr: float = 1e-3
    weight_decay: float = 1e-4
    epochs: int = 50
    device: str = "cuda" if torch.cuda.is_available() else "cpu"

def train_model(model: nn.Module, train_loader: DataLoader, val_loader: Optional[DataLoader], cfg: TrainConfig):
    device = cfg.device
    model = model.to(device)
    opt = torch.optim.AdamW(model.parameters(), lr=cfg.lr, weight_decay=cfg.weight_decay)
    loss_fn = nn.MSELoss()
    history = {"train_loss": [], "val_loss": []}
    for epoch in range(1, cfg.epochs + 1):
        model.train()
        train_loss = 0.0
        for xb, yb in train_loader:
            xb = xb.to(device, dtype=torch.float32)
            yb = yb.to(device, dtype=torch.float32)
            opt.zero_grad()
            pred = model(xb)
            loss = loss_fn(pred, yb)
            loss.backward()
            opt.step()
            train_loss += loss.item() * xb.size(0)
        train_loss /= len(train_loader.dataset)
        history["train_loss"].append(train_loss)
        val_loss = None
        if val_loader is not None and len(val_loader.dataset) > 0:
            model.eval()
            tot = 0.0
            with torch.no_grad():
                for xb, yb in val_loader:
                    xb = xb.to(device, dtype=torch.float32)
                    yb = yb.to(device, dtype=torch.float32)
                    pred = model(xb)
                    loss = nn.functional.mse_loss(pred, yb)
                    tot += loss.item() * xb.size(0)
            val_loss = tot / len(val_loader.dataset)
        history["val_loss"].append(val_loss)
    return model, history

@dataclass
class RunArtifacts:
    model: nn.Module
    scalers: Scalers
    input_cols: List[str]
    target_cols: List[str]
    lookback: int
    horizon: int

def fit_on_csv(csv_path: str,
               window: WindowConfig = WindowConfig(input_cols=["meantemp","humidity","wind_speed","meanpressure"],
                                                   target_cols=["meantemp","humidity","wind_speed","meanpressure"],
                                                   lookback=32, horizon=1),
               train_ratio: float = 0.7,
               val_ratio: float = 0.15,
               cfg: TrainConfig = TrainConfig()):
    df = load_weather_csv(csv_path)
    X, y = make_supervised_sequences_multi(df, window.input_cols, window.target_cols, window.lookback, window.horizon)
    N = X.shape[0]
    n_train = int(N * train_ratio)
    n_val = int(N * val_ratio)
    if n_train + n_val >= N:
        n_val = max(0, N - n_train - 1)
    X_train, y_train = X[:n_train], y[:n_train]
    X_val, y_val = X[n_train:n_train+n_val], y[n_train:n_train+n_val]

    scalers = fit_scalers_multi(X_train, y_train)
    X_train_s = scalers.transform_X(X_train)
    X_val_s   = scalers.transform_X(X_val) if len(X_val) else X_val
    y_train_s = scalers.transform_y(y_train)
    y_val_s   = scalers.transform_y(y_val) if len(X_val) else y_val

    train_ds = WindowedDataset(X_train_s, y_train_s)
    val_ds = WindowedDataset(X_val_s, y_val_s) if len(X_val) else None
    train_loader = DataLoader(train_ds, batch_size=cfg.batch_size, shuffle=True, drop_last=False)
    val_loader = DataLoader(val_ds, batch_size=cfg.batch_size, shuffle=False, drop_last=False) if val_ds is not None else None

    C = len(window.input_cols)
    out_dim = window.horizon * len(window.target_cols)
    model = FTMixerGN(channels=C, seq_len=window.lookback, depth=4, expansion=2, kernel_size=5, out_dim=out_dim)
    model, history = train_model(model, train_loader, val_loader, cfg)

    artifacts = RunArtifacts(model=model.cpu(), scalers=scalers, input_cols=window.input_cols, target_cols=window.target_cols,
                             lookback=window.lookback, horizon=window.horizon)
    return artifacts, history

def predict_next(artifacts: RunArtifacts, df_recent: pd.DataFrame) -> Dict[str, float]:
    df_recent = df_recent.copy()
    if "date" in df_recent.columns:
        df_recent["date"] = pd.to_datetime(df_recent["date"], errors="coerce", infer_datetime_format=True)
        df_recent = df_recent.dropna(subset=["date"]).set_index("date")
    df_recent = df_recent.asfreq("D")
    for c in artifacts.input_cols + artifacts.target_cols:
        df_recent[c] = pd.to_numeric(df_recent[c], errors="coerce")
    cols = list(set(artifacts.input_cols + artifacts.target_cols))
    df_recent[cols] = df_recent[cols].interpolate(limit_direction="both").ffill().bfill()
    if len(df_recent) < artifacts.lookback:
        raise ValueError(f"Need at least {artifacts.lookback} rows for prediction history.")
    last = df_recent.iloc[-artifacts.lookback:]
    X = last[artifacts.input_cols].values.astype(np.float32).T[None, ...]
    Xs = artifacts.scalers.transform_X(X)
    with torch.no_grad():
        y_s = artifacts.model(torch.from_numpy(Xs)).numpy().reshape(1, -1)
    y = artifacts.scalers.inverse_transform_y(y_s).reshape(-1)
    M = len(artifacts.target_cols)
    out = {artifacts.target_cols[j]: float(y[j]) for j in range(M)}
    return out
